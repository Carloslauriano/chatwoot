# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Ai Settings API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }

  describe 'GET /api/v1/accounts/{account.id}/ai_settings' do
    it 'bloqueia agentes' do
      get "/api/v1/accounts/#{account.id}/ai_settings", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it 'salva a chave global e nunca a devolve em claro' do
      patch "/api/v1/accounts/#{account.id}/ai_settings", params: { api_key: 'sk-or-v1-abcdef123456' },
                                                          headers: admin.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.body).not_to include('sk-or-v1-abcdef123456')
      expect(response.parsed_body['configured']).to be(true)
      expect(Ai::Settings.api_key).to eq('sk-or-v1-abcdef123456')
    end

    it 'não apaga a chave quando o campo vem vazio' do
      Ai::Settings.update!(api_key: 'sk-or-v1-abcdef123456')
      patch "/api/v1/accounts/#{account.id}/ai_settings", params: { api_key: '' }, headers: admin.create_new_auth_token, as: :json
      expect(Ai::Settings.api_key).to eq('sk-or-v1-abcdef123456')
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/ai_usage' do
    it 'só administradores veem o consumo' do
      get "/api/v1/accounts/#{account.id}/ai_usage", headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)

      get "/api/v1/accounts/#{account.id}/ai_usage", headers: admin.create_new_auth_token, as: :json
      expect(response).to have_http_status(:success)
      expect(response.parsed_body['totals']).to include('calls' => 0)
    end
  end
end
