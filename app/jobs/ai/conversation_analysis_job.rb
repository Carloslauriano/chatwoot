# Analisa anexos (com cache) e pesquisa soluções; avisa o agente via ActionCable.
class Ai::ConversationAnalysisJob < ApplicationJob
  queue_as :low

  def perform(conversation_id, user_id, extra_text = nil, force = false)
    conversation = Conversation.find(conversation_id)
    user = User.find_by(id: user_id)
    previous = conversation.additional_attributes&.dig('ai_analysis')
    store(conversation, 'status' => 'processing', 'at' => Time.current.iso8601)

    analyses = Ai::AttachmentAnalyzer.new(conversation: conversation, user: user).call
    searcher = Ai::SolutionSearcher.new(conversation: conversation, analyses: analyses, extra_text: extra_text, user: user)
    digest = searcher.context_digest

    # Mesmo contexto da última pesquisa: reaproveita o resultado (a busca web é a parte cara).
    if !force && previous&.dig('status') == 'done' && previous['context_hash'] == digest && previous['result'].present?
      store(conversation, previous.merge('status' => 'done', 'attachments' => analyses.map(&:stringify_keys), 'reused' => true))
    else
      store(conversation, 'status' => 'done', 'attachments' => analyses.map(&:stringify_keys), 'extra_text' => extra_text.to_s,
                          'result' => searcher.call, 'context_hash' => digest, 'at' => Time.current.iso8601)
    end
  rescue Ai::Error => e
    store(conversation, 'status' => 'error', 'error' => e.message) if conversation
  ensure
    broadcast(conversation, user) if conversation && user
  end

  private

  def store(conversation, data)
    attrs = (conversation.additional_attributes || {}).merge('ai_analysis' => data)
    conversation.update_columns(additional_attributes: attrs) # rubocop:disable Rails/SkipsModelValidations
  end

  def broadcast(conversation, user)
    ActionCableBroadcastJob.perform_later([user.pubsub_token], 'ai_analysis.updated',
                                          { conversation_id: conversation.display_id, account_id: conversation.account_id,
                                            ai_analysis: conversation.reload.additional_attributes['ai_analysis'] })
  end
end
