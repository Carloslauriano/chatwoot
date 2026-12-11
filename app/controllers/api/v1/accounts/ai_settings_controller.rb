# Chave global do OpenRouter e modelos da IA (somente administrador).
class Api::V1::Accounts::AiSettingsController < Api::V1::Accounts::BaseController
  before_action :check_authorization

  def show
    render json: Ai::Settings.to_h
  end

  def update
    Ai::Settings.update!(settings_params.to_h)
    render json: Ai::Settings.to_h
  end

  def test
    result = Ai::OpenrouterClient.new.ping
    render json: { ok: true, model: result }
  rescue Ai::Error => e
    render json: { ok: false, error: e.message }, status: :unprocessable_entity
  end

  private

  def settings_params
    params.permit(:api_key, :base_url, :audio_model, :vision_model, :analysis_model, :forum_enabled, :auto_analysis, :erp_lookup_url,
                  :audio_model_auto, :vision_model_auto, :analysis_model_auto)
  end

  def check_authorization(_model = nil)
    authorize :ai_setting, :"#{action_name}?"
  end
end
