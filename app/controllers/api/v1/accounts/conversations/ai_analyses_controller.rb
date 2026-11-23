# Botão "IA" da conversa: lê áudios/imagens (com cache) e pesquisa soluções.
class Api::V1::Accounts::Conversations::AiAnalysesController < Api::V1::Accounts::Conversations::BaseController
  def show
    render json: payload
  end

  def create
    return render(json: { error: 'AI is not configured' }, status: :unprocessable_entity) unless Ai::Settings.configured?

    stored = @conversation.additional_attributes&.dig('ai_analysis')
    return render(json: payload) if processing_recently?(stored) && !force?

    Ai::ConversationAnalysisJob.perform_later(@conversation.id, Current.user.id, params[:extra_text].to_s.strip.presence, force?)
    render json: payload.merge(status: 'processing'), status: :accepted
  end

  private

  def processing_recently?(stored)
    stored&.dig('status') == 'processing' && stored['at'].present? && Time.zone.parse(stored['at']) > 2.minutes.ago
  end

  def force?
    ActiveModel::Type::Boolean.new.cast(params[:force])
  end

  def payload
    { configured: Ai::Settings.configured?, ai_analysis: @conversation.additional_attributes&.dig('ai_analysis') }
  end
end
