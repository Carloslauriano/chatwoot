# Cliente fino para o OpenRouter (API compatível com OpenAI chat/completions).
# Segue o padrão de Captain::JevClient: Faraday com timeouts explícitos.
module Ai
  class OpenrouterClient
    OPEN_TIMEOUT = 5
    READ_TIMEOUT = 90

    Result = Struct.new(:content, :model, :prompt_tokens, :completion_tokens, :total_tokens, :cost_usd, :tool_calls, :message,
                          keyword_init: true)

    def initialize(settings: Ai::Settings)
      @settings = settings
    end

    # messages: formato OpenAI. extra: { plugins: [...], response_format: {...} }
    def chat(model:, messages:, **extra)
      raise Ai::Error, I18n.t('ai.errors.not_configured', default: 'OpenRouter API key is not configured') unless @settings.configured?
      raise Ai::Error, 'AI model is not configured' if model.blank?

      body = { model: model, messages: messages, usage: { include: true } }.merge(extra.compact)
      response = connection.post('chat/completions', body)
      parse(response, model)
    rescue Faraday::Error => e
      Rails.logger.warn "[Ai::OpenrouterClient] #{e.class}: #{e.message}"
      raise Ai::Error, 'Could not reach OpenRouter. Try again in a moment.'
    end

    # Chamada mínima para validar chave/modelo na tela de configurações.
    def ping
      chat(model: @settings.effective_model(:analysis), messages: [{ role: 'user', content: 'ok' }], max_tokens: 1).model
    end

    private

    def connection
      @connection ||= Faraday.new(url: "#{@settings.base_url}/") do |f|
        f.request :json
        f.response :json, content_type: /json/
        f.headers['Authorization'] = "Bearer #{@settings.api_key}"
        f.headers['X-Title'] = 'Chatwoot AI'
        f.options.open_timeout = OPEN_TIMEOUT
        f.options.timeout = READ_TIMEOUT
      end
    end

    def parse(response, model)
      body = response.body.is_a?(Hash) ? response.body : {}
      raise Ai::Error, error_message(response.status, body) unless response.success? && body['error'].blank?

      usage = body['usage'] || {}
      Result.new(
        content: body.dig('choices', 0, 'message', 'content').to_s,
        model: body['model'] || model,
        prompt_tokens: usage['prompt_tokens'].to_i,
        completion_tokens: usage['completion_tokens'].to_i,
        total_tokens: usage['total_tokens'].to_i,
        cost_usd: usage['cost'],
        tool_calls: Array(body.dig('choices', 0, 'message', 'tool_calls')),
        message: body.dig('choices', 0, 'message')
      )
    end

    def error_message(status, body)
      detail = body.dig('error', 'message').presence
      return 'Invalid OpenRouter API key' if status == 401
      return 'OpenRouter credits exhausted or limit reached' if status == 402

      "OpenRouter error (#{status})#{": #{detail}" if detail}"
    end
  end
end
