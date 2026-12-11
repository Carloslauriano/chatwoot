# Análise de IA automática (ver AiAnalysisListener). Filtra o que não vale o custo antes de chamar a análise:
# conversa fechada, contexto curto demais (só "oi"), análise rodando, limite por conversa, ou o cliente ainda escrevendo.
# O reaproveitamento por context_hash do Ai::ConversationAnalysisJob evita pagar de novo quando nada mudou.
class Ai::AutoAnalysisJob < ApplicationJob
  queue_as :low

  MAX_AUTO_PER_CONVERSATION = 3
  MIN_CONTEXT_CHARS = 30
  PROCESSING_WINDOW = 2.minutes

  def perform(conversation_id, trigger, message_id = nil)
    conversation = Conversation.find_by(id: conversation_id)
    return unless conversation && runnable?(conversation, trigger, message_id)

    Ai::ConversationAnalysisJob.perform_now(conversation.id, nil, nil, false, trigger)
  end

  private

  def runnable?(conversation, trigger, message_id)
    return false unless enabled? && conversation.open?
    return false if trigger == 'auto_idle' && still_typing?(conversation, message_id)
    return false if processing?(conversation)
    return false if conversation.ai_analyses.automatic.count >= MAX_AUTO_PER_CONVERSATION

    enough_context?(conversation)
  end

  def enabled?
    Ai::Settings.configured? && Ai::Settings.auto_analysis_enabled?
  end

  # Chegou outra mensagem do cliente depois da que agendou este job: o job dela cuida da análise.
  def still_typing?(conversation, message_id)
    last_id = conversation.messages.incoming.where(private: false).maximum(:id)
    message_id.present? && last_id != message_id
  end

  def processing?(conversation)
    stored = conversation.additional_attributes&.dig('ai_analysis')
    return false unless stored&.dig('status') == 'processing' && stored['at'].present?

    Time.zone.parse(stored['at']) > PROCESSING_WINDOW.ago
  rescue ArgumentError
    false
  end

  def enough_context?(conversation)
    incoming = conversation.messages.incoming.where(private: false)
    text = incoming.where.not(content: [nil, '']).pluck(:content).join(' ').squish
    return true if text.length >= MIN_CONTEXT_CHARS

    Attachment.exists?(message_id: incoming.select(:id), file_type: %i[audio image])
  end
end
