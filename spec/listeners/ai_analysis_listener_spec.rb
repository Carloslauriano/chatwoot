# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AiAnalysisListener do
  let(:listener) { described_class.instance }
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account, status: :open) }
  let(:agent) { create(:user, account: account, role: :agent) }

  def event_for(message)
    Events::Base.new('message.created', Time.zone.now, message: message)
  end

  def build_message(**attrs)
    create(:message, conversation: conversation, account: account, inbox: conversation.inbox, **attrs)
  end

  before { allow(Ai::Settings).to receive_messages(configured?: true, auto_analysis_enabled?: true) }

  it 'agenda a análise para 2 minutos depois da mensagem do cliente' do
    message = build_message(message_type: :incoming, content: 'NF-e rejeitada')

    expect { listener.message_created(event_for(message)) }
      .to have_enqueued_job(Ai::AutoAnalysisJob).with(conversation.id, 'auto_idle', message.id)
  end

  it 'analisa na primeira resposta humana' do
    message = build_message(message_type: :outgoing, sender: agent, content: 'Olá, vou verificar')

    expect { listener.message_created(event_for(message)) }
      .to have_enqueued_job(Ai::AutoAnalysisJob).with(conversation.id, 'auto_agent_reply')
  end

  it 'ignora as respostas humanas seguintes e as notas privadas' do
    build_message(message_type: :outgoing, sender: agent, content: 'primeira')
    second = build_message(message_type: :outgoing, sender: agent, content: 'segunda')
    note = build_message(message_type: :outgoing, sender: agent, content: 'nota', private: true)

    expect { [second, note].each { |m| listener.message_created(event_for(m)) } }.not_to have_enqueued_job(Ai::AutoAnalysisJob)
  end

  it 'ignora a resposta do robô' do
    bot = create(:agent_bot, account: account)
    message = build_message(message_type: :outgoing, sender: bot, content: 'Como posso ajudar?')

    expect { listener.message_created(event_for(message)) }.not_to have_enqueued_job(Ai::AutoAnalysisJob)
  end
end
