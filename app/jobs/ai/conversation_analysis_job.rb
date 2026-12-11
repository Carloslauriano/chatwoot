# Analisa anexos (com cache) e pesquisa soluções; avisa os agentes via ActionCable.
# trigger: 'manual' (botão IA), 'auto_idle' (cliente parou de escrever) ou 'auto_agent_reply' (atendente respondeu).
# Cada execução concluída vira uma linha em ai_analyses (histórico); additional_attributes['ai_analysis'] guarda a última.
class Ai::ConversationAnalysisJob < ApplicationJob
  queue_as :low

  def perform(conversation_id, user_id, extra_text = nil, force = false, trigger = 'manual')
    conversation = Conversation.find(conversation_id)
    user = User.find_by(id: user_id)
    previous = conversation.additional_attributes&.dig('ai_analysis')
    store(conversation, 'status' => 'processing', 'at' => Time.current.iso8601, 'trigger' => trigger)

    analyses = Ai::AttachmentAnalyzer.new(conversation: conversation, user: user).call
    searcher = Ai::SolutionSearcher.new(conversation: conversation, analyses: analyses, extra_text: extra_text, user: user)
    data = analysis_data(previous, searcher, analyses.map(&:stringify_keys), extra_text, force, trigger)
    store(conversation, data)
    record_history(conversation, user, trigger, data)
  rescue Ai::Error => e
    if conversation
      store(conversation, 'status' => 'error', 'error' => e.message, 'trigger' => trigger)
      record_history(conversation, user, trigger, 'status' => 'error', 'error' => e.message, 'extra_text' => extra_text.to_s)
    end
  ensure
    broadcast(conversation, user) if conversation
  end

  private

  # Mesmo contexto da última pesquisa: reaproveita o resultado (a busca web é a parte cara).
  # Reaproveitada mantém o `at` da análise original: é ele que identifica a análise nos votos (ai_feedbacks).
  def analysis_data(previous, searcher, attachments, extra_text, force, trigger) # rubocop:disable Metrics/ParameterLists
    digest = searcher.context_digest
    if !force && previous&.dig('status') == 'done' && previous['context_hash'] == digest && previous['result'].present?
      return previous.merge('status' => 'done', 'attachments' => attachments, 'reused' => true, 'trigger' => trigger)
    end

    { 'status' => 'done', 'attachments' => attachments, 'extra_text' => extra_text.to_s, 'result' => searcher.call,
      'context_hash' => digest, 'at' => Time.current.iso8601, 'trigger' => trigger }
  end

  def store(conversation, data)
    attrs = (conversation.additional_attributes || {}).merge('ai_analysis' => data)
    conversation.update_columns(additional_attributes: attrs) # rubocop:disable Rails/SkipsModelValidations
  end

  def record_history(conversation, user, trigger, data)
    result = data['result'] || {}
    conversation.ai_analyses.create!(
      account_id: conversation.account_id, user: user, trigger: trigger, status: data['status'],
      erp_version: result['erp_version'], extra_text: data['extra_text'].presence, context_hash: data['context_hash'],
      reused: data['reused'] == true, result: result, attachments: data['attachments'] || [], error: data['error']&.truncate(250)
    )
  rescue ActiveRecord::ActiveRecordError => e
    # O histórico não pode derrubar a análise que o agente já está vendo.
    Rails.logger.error("[Ai::ConversationAnalysisJob] history #{conversation.id}: #{e.message}")
  end

  # Manual: só quem pediu. Automática: todos os agentes da caixa de entrada (e administradores).
  def broadcast(conversation, user)
    tokens = user ? [user.pubsub_token] : inbox_tokens(conversation)
    return if tokens.blank?

    ActionCableBroadcastJob.perform_later(tokens, 'ai_analysis.updated',
                                          { conversation_id: conversation.display_id, account_id: conversation.account_id,
                                            ai_analysis: conversation.reload.additional_attributes['ai_analysis'] })
  end

  def inbox_tokens(conversation)
    (conversation.inbox.members.pluck(:pubsub_token) + conversation.account.administrators.pluck(:pubsub_token)).compact.uniq
  end
end
