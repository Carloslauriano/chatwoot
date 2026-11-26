# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Ai Usage API', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:team) { create(:team, account: account, name: 'Suporte N1') }

  def log_ai(conversation, feature: 'analysis')
    AiUsageLog.create!(account: account, conversation_id: conversation.id, feature: feature)
  end

  def vote(conversation, helpful:, user: create(:user, account: account))
    create(:ai_feedback, account: account, conversation: conversation, user: user, helpful: helpful)
  end

  describe 'GET /api/v1/accounts/{account.id}/ai_usage (bloco feedback)' do
    it 'calcula a % de conversas analisadas com voto e os votos úteis' do
      voted_twice = create(:conversation, account: account)
      voted_once = create(:conversation, account: account)
      no_vote = create(:conversation, account: account)
      [voted_twice, voted_once, no_vote].each { |c| log_ai(c) }
      log_ai(voted_twice, feature: 'mcp')
      vote(voted_twice, helpful: true)
      vote(voted_twice, helpful: false)
      vote(voted_once, helpful: true)

      get "/api/v1/accounts/#{account.id}/ai_usage", headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['feedback']).to eq(
        'analyzed' => 3, 'voted' => 2, 'pct_voted' => 66.7,
        'votes' => 3, 'helpful' => 2, 'not_helpful' => 1, 'pct_helpful' => 66.7
      )
    end

    it 'devolve zeros sem dados' do
      get "/api/v1/accounts/#{account.id}/ai_usage", headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['feedback']).to include('analyzed' => 0, 'pct_voted' => 0, 'votes' => 0, 'pct_helpful' => 0)
    end
  end

  describe 'GET /api/v1/accounts/{account.id}/ai_usage/report' do
    let(:url) { "/api/v1/accounts/#{account.id}/ai_usage/report" }

    it 'só administradores veem o relatório' do
      get url, headers: agent.create_new_auth_token, as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it 'calcula a % de conversas com IA no total e por time' do
      team_with_ai = create(:conversation, account: account, team: team)
      create(:conversation, account: account, team: team)
      no_team_with_ai = create(:conversation, account: account)
      create(:conversation, account: account)
      create(:conversation, account: account)
      log_ai(team_with_ai)
      log_ai(team_with_ai, feature: 'mcp')
      log_ai(no_team_with_ai, feature: 'audio')
      vote(team_with_ai, helpful: true)
      vote(team_with_ai, helpful: false)

      get url, headers: admin.create_new_auth_token, as: :json

      body = response.parsed_body
      expect(body['totals']).to eq('conversations' => 5, 'with_ai' => 2, 'pct_ai' => 40.0,
                                   'votes' => 2, 'helpful' => 1, 'pct_helpful' => 50.0)
      expect(body['by_team']).to eq([
                                      { 'team_id' => nil, 'name' => nil, 'conversations' => 3, 'with_ai' => 1, 'pct_ai' => 33.3,
                                        'votes' => 0, 'helpful' => 0, 'pct_helpful' => 0 },
                                      { 'team_id' => team.id, 'name' => 'Suporte N1', 'conversations' => 2, 'with_ai' => 1,
                                        'pct_ai' => 50.0, 'votes' => 2, 'helpful' => 1, 'pct_helpful' => 50.0 }
                                    ])
      expect(body['by_day'].sum { |d| d['conversations'] }).to eq(5)
      expect(body['by_day'].sum { |d| d['with_ai'] }).to eq(2)
    end

    it 'ignora conversas fora do período' do
      old = create(:conversation, account: account, created_at: 60.days.ago)
      log_ai(old)

      get url, headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['totals']).to include('conversations' => 0, 'with_ai' => 0, 'pct_ai' => 0)
    end

    it 'não mistura dados de outra conta' do
      other = create(:conversation, account: create(:account))
      AiUsageLog.create!(account: other.account, conversation_id: other.id, feature: 'analysis')

      get url, headers: admin.create_new_auth_token, as: :json

      expect(response.parsed_body['totals']['conversations']).to eq(0)
    end
  end
end
