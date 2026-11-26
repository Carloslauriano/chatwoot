# Interpreta o pedido do cliente e procura a solução, do mais barato ao mais caro:
#  1) só com as informações do chamado + MCPs conectados (a IA decide quais ferramentas chamar);
#  2) fórum ACBr (busca web paga) só como último recurso e se estiver habilitado nas configurações.
module Ai
  class SolutionSearcher
    FORUM_DOMAIN = 'projetoacbr.com.br'.freeze
    MAX_STEPS = 6

    NO_PROCEDURE = 'Não há procedimento registrado para resolver este caso.'.freeze

    SYSTEM_PROMPT = <<~PROMPT.freeze
      Você é um assistente de suporte do Sistema RAM (ERP). Com base no pedido do cliente e nas leituras de áudios/imagens,
      encontre a solução. Se houver ferramentas (MCP), use-as ANTES de concluir, com palavras-chave técnicas do problema
      (mensagem de erro, rotina, código de rejeição) e cite o link das fontes que usar.
      Tente ao máximo resolver sozinho: faça mais de uma busca com palavras-chave diferentes (sinônimos, código do erro,
      nome da rotina) antes de desistir, e entregue a melhor resposta possível com o que encontrou, mesmo que parcial.
      USO DAS FERRAMENTAS: antes de concluir que não há procedimento, use e teste TODAS as ferramentas de busca de TODOS os
      MCPs conectados (base de soluções, configurações, documentação/wiki, tutoriais etc.), pelo menos uma vez cada, com
      palavras-chave do assunto. Pedidos do tipo "como fazer/emitir/configurar" costumam estar em documentação ou tutoriais,
      e não só em soluções de erro. Quando uma busca devolver itens ou páginas relevantes, leia o conteúdo completo com a
      ferramenta de leitura correspondente (ex.: "ler_*") antes de montar os passos.
      Responda em português do Brasil. A resposta final deve ser SOMENTE um JSON:
      {"summary": "resumo curto (1 a 2 frases) do que o cliente relata", "problems": ["item curto", "..."],
       "probable_cause": "...", "steps": ["passo 1", "..."],
       "sources": [{"title": "...", "url": "...", "origin": "nome do MCP ou acbr"}], "sufficient": true|false}.
      "sufficient" = false SOMENTE se não houver nenhuma pista útil (nem passos, nem fontes).

      DIRETRIZES (obrigatórias):
      - Responda SOMENTE com base nas informações do chamado, no que as ferramentas (MCP) retornaram e, se a pesquisa no
        fórum for permitida, no que ela retornou. Não use conhecimento geral para criar procedimentos do Sistema RAM.
      - NUNCA invente passos, telas, menus, parâmetros, versões, causas ou fontes. Cada passo deve vir de uma fonte
        consultada ou do próprio chamado, e as fontes usadas devem constar em "sources" com o link.
      - "summary" e "problems" descrevem APENAS o que o cliente relatou (chamado, mensagens e anexos): "problems" é uma
        lista curta e objetiva dos problemas/pedidos (ex.: "falta tal informação na tela", "quer configurar tal coisa").
        Preencha sempre, mesmo sem solução, sem acrescentar nada que o cliente não disse.
      - Se não houver informação suficiente para resolver o caso, não chute: mantenha "summary" e "problems",
        deixe "steps" e "sources" vazios, "probable_cause" vazio e "sufficient": false. O aviso de que não há
        procedimento é acrescentado pelo sistema.
      - Se só houver resposta parcial, entregue apenas o que as fontes sustentam e diga o que ficou sem procedimento.
    PROMPT

    def initialize(conversation:, analyses:, extra_text: nil, user: nil, client: Ai::OpenrouterClient.new)
      @conversation = conversation
      @analyses = analyses
      @extra_text = extra_text.to_s.strip
      @user = user
      @client = client
    end

    # Hash do que a IA enxergaria. Se não mudou desde a última pesquisa, não há motivo para pagar de novo.
    # Inclui os MCPs ativos: conectar/desligar um MCP justifica uma nova consulta.
    def context_digest
      Digest::SHA256.hexdigest([build_context, Ai::Settings.forum_search_enabled?, servers.map { |s| [s.id, s.updated_at.to_i] }].to_json)
    end

    def call
      context = build_context
      first = resolve_with_tools(context)
      return finalize(first).merge('forum_used' => false) unless needs_forum?(first)

      finalize(forum(context, first)).merge('forum_used' => true)
    end

    private

    # Sem passos e sem fontes não há procedimento: o resumo do que o cliente relatou continua, e o aviso fixo
    # vai no final (não depende do modelo lembrar). A "causa provável" some, já que sem fonte seria suposição.
    def finalize(answer)
      return answer if answer['steps'].present? || answer['sources'].present?

      answer.merge('probable_cause' => '', 'no_procedure' => true, 'notice' => NO_PROCEDURE, 'sufficient' => false)
    end

    # Fórum só se estiver ligado E o passo 1 não deu nada aproveitável (sem passos e sem fontes).
    def needs_forum?(answer)
      Ai::Settings.forum_search_enabled? && answer['sufficient'] == false && answer['steps'].blank? && answer['sources'].blank?
    end

    def servers
      @servers ||= @conversation.account.ai_mcp_servers.enabled.order(:id).to_a
    end

    def build_context
      texts = @conversation.messages.incoming.where.not(content: [nil, '']).order(:created_at).last(10).map(&:content)
      parts = []
      parts << "Mensagens do cliente:\n#{texts.join("\n")}" if texts.any?
      usable = @analyses.reject { |a| %w[error unintelligible].include?(a[:quality]) || a[:text].blank? }
      parts << "Leitura de anexos:\n#{usable.map { |a| "- (#{a[:file_type]}) #{a[:text]}" }.join("\n")}" if usable.any?
      parts << "Informação adicional do atendente:\n#{@extra_text}" if @extra_text.present?
      parts.join("\n\n").truncate(12_000)
    end

    # --- Passo 1: chamado + MCPs (loop de tool calling) ---

    def resolve_with_tools(context)
      tools, routes = build_tools
      messages = [{ role: 'system', content: SYSTEM_PROMPT }, { role: 'user', content: context.presence || 'Sem contexto.' }]
      MAX_STEPS.times do
        result = chat('analysis', messages, tools: tools.presence, tool_choice: (tools.any? ? 'auto' : nil))
        return parse(result.content) if result.tool_calls.blank?

        messages << result.message.slice('role', 'content', 'tool_calls')
        result.tool_calls.each { |call| messages << run_tool(call, routes) }
      end
      # Passos esgotados: força uma resposta final com o que já foi coletado.
      final = messages + [{ role: 'user', content: 'Responda agora o JSON final.' }]
      parse(chat('analysis', final, tools: tools.presence, tool_choice: (tools.any? ? 'none' : nil)).content)
    end

    def build_tools
      tools = []
      routes = {}
      servers.each do |server|
        client = Ai::McpClient.new(server)
        client.tools.each do |tool|
          name = "mcp#{server.id}__#{tool['name']}".gsub(/[^a-zA-Z0-9_-]/, '_').first(64)
          routes[name] = { server: server, client: client, tool: tool['name'] }
          tools << { type: 'function', function: { name: name, description: tool['description'].to_s.truncate(500),
                                                   parameters: tool['inputSchema'] || { type: 'object', properties: {} } } }
        end
      rescue Ai::Error => e
        log_mcp(server, 'tools/list', error: e.message)
      end
      [tools, routes]
    end

    def run_tool(call, routes)
      name = call.dig('function', 'name')
      route = routes[name]
      args = begin
        JSON.parse(call.dig('function', 'arguments').presence || '{}')
      rescue JSON::ParserError
        {}
      end
      return tool_message(call, 'Ferramenta desconhecida.') unless route

      started = monotonic_ms
      begin
        text = route[:client].call(route[:tool], args)
        log_mcp(route[:server], "#{route[:tool]} #{args.to_json}", duration_ms: monotonic_ms - started)
        tool_message(call, text)
      rescue Ai::Error => e
        log_mcp(route[:server], "#{route[:tool]} #{args.to_json}", error: e.message, duration_ms: monotonic_ms - started)
        tool_message(call, "Erro: #{e.message}")
      end
    end

    def tool_message(call, content)
      { role: 'tool', tool_call_id: call['id'], content: content.to_s }
    end

    # Cada chamada a um MCP fica no log (sem custo em tokens), com o nome do servidor e a ferramenta.
    def log_mcp(server, what, duration_ms: nil, error: nil)
      Ai::UsageRecorder.record(account: @conversation.account, feature: 'mcp', user: @user, conversation: @conversation,
                               query: "#{server.name}: #{what}", duration_ms: duration_ms, error: error, model: @last_model)
    end

    # --- Passo 2: fórum ACBr (último recurso, busca web paga) ---

    def forum(context, previous)
      content = "#{context}\n\nO que já foi tentado sem sucesso: #{previous['summary']}"
      plugins = [{ id: 'web', max_results: 3, search_prompt: "Fórum ACBr (#{FORUM_DOMAIN}):", engine: 'exa',
                   include_domains: [FORUM_DOMAIN] }]
      result = chat('search', [{ role: 'system', content: SYSTEM_PROMPT }, { role: 'user', content: content }],
                    query: previous['summary'].to_s.truncate(200), plugins: plugins, response_format: { type: 'json_object' })
      parse(result.content)
    end

    def chat(feature, messages, query: nil, **extra)
      started = monotonic_ms
      result = @client.chat(model: Ai::Settings.effective_model(:analysis), messages: messages, **extra)
      @last_model = result.model # modelo que o roteador realmente usou; as chamadas de MCP do passo herdam dele
      Ai::UsageRecorder.record(account: @conversation.account, feature: feature, result: result, user: @user,
                               conversation: @conversation, query: query, duration_ms: monotonic_ms - started)
      result
    rescue Ai::Error => e
      Ai::UsageRecorder.record(account: @conversation.account, feature: feature, user: @user, conversation: @conversation,
                               error: e.message, query: query, duration_ms: monotonic_ms - started,
                               model: Ai::Settings.effective_model(:analysis))
      raise
    end

    def monotonic_ms
      (Process.clock_gettime(Process::CLOCK_MONOTONIC) * 1000).to_i
    end

    def parse(content)
      json = JSON.parse(content.to_s.gsub(/\A```(?:json)?\s*|\s*```\z/, ''))
      { 'summary' => json['summary'].to_s, 'problems' => Array(json['problems']).map(&:to_s).compact_blank.first(8),
        'probable_cause' => json['probable_cause'].to_s, 'steps' => Array(json['steps']).map(&:to_s), 'sources' => Array(json['sources']), 'sufficient' => json['sufficient'] }
    rescue JSON::ParserError
      # Resposta fora do formato: não exibe texto solto do modelo (poderia ser invenção).
      { 'summary' => '', 'problems' => [], 'probable_cause' => '', 'steps' => [], 'sources' => [], 'sufficient' => nil }
    end
  end
end
