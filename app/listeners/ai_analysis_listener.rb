# Dispara a análise de IA sem o atendente pedir:
#  - cliente parou de escrever: cada mensagem do cliente agenda uma análise para daqui a IDLE_DELAY; se chegar outra
#    mensagem antes, a anterior desiste (debounce no Ai::AutoAnalysisJob);
#  - atendente começou a responder: na primeira resposta humana (não privada) da conversa.
class AiAnalysisListener < BaseListener
  IDLE_DELAY = 2.minutes

  def message_created(event)
    message, = extract_message_and_account(event)
    return unless Ai::Settings.configured? && Ai::Settings.auto_analysis_enabled?
    return unless message.conversation&.open?

    if customer_message?(message)
      Ai::AutoAnalysisJob.set(wait: IDLE_DELAY).perform_later(message.conversation_id, 'auto_idle', message.id)
    elsif first_human_reply?(message)
      Ai::AutoAnalysisJob.perform_later(message.conversation_id, 'auto_agent_reply')
    end
  end

  private

  def customer_message?(message)
    message.incoming? && !message.private?
  end

  # Resposta digitada por um agente (não robô, automação nem campanha), visível ao cliente.
  def human_reply?(message)
    message.outgoing? && !message.private? && message.sender_type == 'User' &&
      message.content_attributes['automation_rule_id'].blank? && message.additional_attributes['campaign_id'].blank?
  end

  def first_human_reply?(message)
    return false unless human_reply?(message)

    !message.conversation.messages.outgoing.where(sender_type: 'User', private: false).where.not(id: message.id).exists?
  end
end
