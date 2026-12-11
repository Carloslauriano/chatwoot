# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ai::ConversationAnalysisJob do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:agent) { create(:user, account: account, role: :agent) }
  let(:searcher) { instance_double(Ai::SolutionSearcher, context_digest: 'abc') }
  let(:answer) { { 'summary' => 'NF-e rejeitada', 'steps' => ['Atualize.'], 'erp_version' => '18.0.3.6' } }

  before do
    create(:inbox_member, inbox: conversation.inbox, user: agent)
    allow(Ai::AttachmentAnalyzer).to receive(:new).and_return(instance_double(Ai::AttachmentAnalyzer, call: []))
    allow(Ai::SolutionSearcher).to receive(:new).and_return(searcher)
    allow(searcher).to receive(:call).and_return(answer)
  end

  it 'guarda a última análise e grava o histórico' do
    described_class.perform_now(conversation.id, agent.id, 'rejeição 539')

    expect(conversation.reload.additional_attributes.dig('ai_analysis', 'result', 'summary')).to eq('NF-e rejeitada')
    entry = conversation.ai_analyses.last
    expect(entry).to have_attributes(trigger: 'manual', status: 'done', user_id: agent.id, erp_version: '18.0.3.6',
                                     extra_text: 'rejeição 539', reused: false)
  end

  it 'reaproveita o resultado com o mesmo contexto, mantém o at e registra reused' do
    described_class.perform_now(conversation.id, agent.id)
    first_at = conversation.reload.additional_attributes.dig('ai_analysis', 'at')
    travel 1.minute do
      described_class.perform_now(conversation.id, nil, nil, false, 'auto_idle')
    end

    expect(searcher).to have_received(:call).once
    expect(conversation.reload.additional_attributes.dig('ai_analysis', 'at')).to eq(first_at)
    expect(conversation.ai_analyses.order(:id).pluck(:trigger, :reused)).to eq([['manual', false], ['auto_idle', true]])
  end

  it 'avisa os agentes da caixa de entrada quando a análise é automática' do
    expect do
      described_class.perform_now(conversation.id, nil, nil, false, 'auto_agent_reply')
    end.to have_enqueued_job(ActionCableBroadcastJob).with(array_including(agent.pubsub_token), 'ai_analysis.updated', anything)
  end

  it 'grava o erro no histórico' do
    allow(searcher).to receive(:call).and_raise(Ai::Error, 'sem crédito')

    described_class.perform_now(conversation.id, agent.id)

    expect(conversation.ai_analyses.last).to have_attributes(status: 'error', error: 'sem crédito')
  end
end
