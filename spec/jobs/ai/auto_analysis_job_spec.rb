# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ai::AutoAnalysisJob do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account, status: :open) }

  def incoming(content)
    create(:message, conversation: conversation, account: account, inbox: conversation.inbox, message_type: :incoming, content: content)
  end

  before do
    allow(Ai::Settings).to receive_messages(configured?: true, auto_analysis_enabled?: true)
    allow(Ai::ConversationAnalysisJob).to receive(:perform_now)
  end

  it 'analisa quando a última mensagem do cliente ainda é a que agendou o job' do
    message = incoming('Minha NF-e está sendo rejeitada com o código 539')

    described_class.perform_now(conversation.id, 'auto_idle', message.id)

    expect(Ai::ConversationAnalysisJob).to have_received(:perform_now).with(conversation.id, nil, nil, false, 'auto_idle')
  end

  it 'desiste quando o cliente mandou outra mensagem depois' do
    first = incoming('Minha NF-e está sendo rejeitada com o código 539')
    incoming('e também não imprime')

    described_class.perform_now(conversation.id, 'auto_idle', first.id)

    expect(Ai::ConversationAnalysisJob).not_to have_received(:perform_now)
  end

  it 'não analisa só um "oi"' do
    message = incoming('oi')

    described_class.perform_now(conversation.id, 'auto_idle', message.id)

    expect(Ai::ConversationAnalysisJob).not_to have_received(:perform_now)
  end

  it 'respeita o limite de análises automáticas por conversa' do
    incoming('Minha NF-e está sendo rejeitada com o código 539')
    3.times { conversation.ai_analyses.create!(account: account, trigger: 'auto_idle', status: 'done') }

    described_class.perform_now(conversation.id, 'auto_agent_reply')

    expect(Ai::ConversationAnalysisJob).not_to have_received(:perform_now)
  end

  it 'não roda com a análise automática desligada' do
    allow(Ai::Settings).to receive(:auto_analysis_enabled?).and_return(false)
    incoming('Minha NF-e está sendo rejeitada com o código 539')

    described_class.perform_now(conversation.id, 'auto_agent_reply')

    expect(Ai::ConversationAnalysisJob).not_to have_received(:perform_now)
  end
end
