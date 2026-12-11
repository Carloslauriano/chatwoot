# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Conversation AI Analysis API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:conversation) { create(:conversation, account: account) }
  let(:analysis_at) { 1.hour.ago.change(usec: 0) }
  let(:feedback_url) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/ai_analysis/feedback" }
  let(:show_url) { "/api/v1/accounts/#{account.id}/conversations/#{conversation.display_id}/ai_analysis" }

  before { create(:inbox_member, inbox: conversation.inbox, user: agent) }

  def store_analysis(status: 'done', at: analysis_at)
    conversation.update!(additional_attributes: { 'ai_analysis' => { 'status' => status, 'at' => at.iso8601, 'result' => {} } })
  end

  describe 'PUT feedback' do
    it 'recusa voto sem análise concluída' do
      store_analysis(status: 'processing')
      put feedback_url, params: { helpful: true }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(AiFeedback.count).to eq(0)
    end

    it 'recusa helpful inválido' do
      store_analysis
      put feedback_url, params: { helpful: '' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end

    it 'registra o voto do agente na análise atual' do
      store_analysis
      put feedback_url, params: { helpful: true }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:success)
      expect(response.parsed_body['my_feedback']).to be(true)
      vote = AiFeedback.last
      expect([vote.account_id, vote.user_id, vote.conversation_id]).to eq([account.id, agent.id, conversation.id])
      expect(vote.analysis_at).to eq(analysis_at)
    end

    it 'troca o voto em vez de duplicar' do
      store_analysis
      put feedback_url, params: { helpful: true }, headers: agent.create_new_auth_token, as: :json
      put feedback_url, params: { helpful: false }, headers: agent.create_new_auth_token, as: :json

      expect(AiFeedback.count).to eq(1)
      expect(AiFeedback.last.helpful).to be(false)
    end

    it 'trata uma reanálise como análise nova' do
      store_analysis
      put feedback_url, params: { helpful: true }, headers: agent.create_new_auth_token, as: :json
      store_analysis(at: analysis_at + 10.minutes)
      put feedback_url, params: { helpful: false }, headers: agent.create_new_auth_token, as: :json

      expect(AiFeedback.count).to eq(2)
    end
  end

  describe 'GET ai_analysis' do
    it 'devolve o histórico de análises, mais recente primeiro' do
      store_analysis
      conversation.ai_analyses.create!(account: account, trigger: 'manual', status: 'done', result: { 'summary' => 'antiga' },
                                       created_at: 2.hours.ago)
      conversation.ai_analyses.create!(account: account, trigger: 'auto_idle', status: 'done', erp_version: '18.0.3.6',
                                       result: { 'summary' => 'nova' })

      get show_url, headers: agent.create_new_auth_token, as: :json

      history = response.parsed_body['history']
      expect(history.pluck('summary')).to eq(%w[nova antiga])
      expect(history.first).to include('trigger' => 'auto_idle', 'erp_version' => '18.0.3.6')
    end

    it 'devolve o voto do agente atual na análise atual' do
      store_analysis
      create(:ai_feedback, account: account, conversation: conversation, user: agent, analysis_at: analysis_at, helpful: false)

      get show_url, headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['my_feedback']).to be(false)
    end

    it 'devolve nil quando o agente ainda não votou' do
      store_analysis
      get show_url, headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body['my_feedback']).to be_nil
    end
  end
end
