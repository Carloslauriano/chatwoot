# Botão "IA" da conversa: lê áudios/imagens (com cache) e pesquisa soluções.
class Api::V1::Accounts::Conversations::AiAnalysesController < Api::V1::Accounts::Conversations::BaseController
  def show
    render json: payload
  end

  def create
    return render(json: { error: 'AI is not configured' }, status: :unprocessable_entity) unless Ai::Settings.configured?

    stored = stored_analysis
    return render(json: payload) if processing_recently?(stored) && !force?

    Ai::ConversationAnalysisJob.perform_later(@conversation.id, Current.user.id, params[:extra_text].to_s.strip.presence, force?)
    render json: payload.merge(status: 'processing'), status: :accepted
  end

  # Voto "foi útil?" do agente atual na análise atual. Um voto por agente por análise; votar de novo troca o voto.
  def feedback
    analysis_at = current_analysis_at
    return render(json: { error: 'No finished AI analysis to rate' }, status: :unprocessable_entity) unless analysis_at

    helpful = ActiveModel::Type::Boolean.new.cast(params[:helpful])
    return render(json: { error: 'helpful must be true or false' }, status: :unprocessable_entity) if helpful.nil?

    vote = @conversation.ai_feedbacks.find_or_initialize_by(user: Current.user, analysis_at: analysis_at)
    vote.update!(account: Current.account, helpful: helpful)
    render json: { my_feedback: vote.helpful }
  end

  private

  def stored_analysis
    @conversation.additional_attributes&.dig('ai_analysis')
  end

  def processing_recently?(stored)
    stored&.dig('status') == 'processing' && stored['at'].present? && Time.zone.parse(stored['at']) > 2.minutes.ago
  end

  def force?
    ActiveModel::Type::Boolean.new.cast(params[:force])
  end

  # Só análises concluídas podem ser avaliadas; o `at` identifica a análise.
  def current_analysis_at
    stored = stored_analysis
    return unless stored&.dig('status') == 'done' && stored['at'].present?

    Time.zone.parse(stored['at'])
  rescue ArgumentError
    nil
  end

  def my_feedback
    analysis_at = current_analysis_at
    return unless analysis_at

    @conversation.ai_feedbacks.find_by(user: Current.user, analysis_at: analysis_at)&.helpful
  end

  def payload
    { configured: Ai::Settings.configured?, ai_analysis: stored_analysis, my_feedback: my_feedback, history: history }
  end

  # Últimas análises da conversa (mais recente primeiro), para o atendente ver o que já foi sugerido.
  def history
    @conversation.ai_analyses.recent_first.limit(10).map(&:summary_entry)
  end
end
