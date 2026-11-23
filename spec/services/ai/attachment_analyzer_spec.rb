# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ai::AttachmentAnalyzer do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:message) { create(:message, conversation: conversation, account: account, inbox: conversation.inbox, message_type: :incoming) }
  let(:attachment) { message.attachments.new(account_id: account.id, file_type: :audio) }
  let(:client) { instance_double(Ai::OpenrouterClient) }
  let(:result) do
    Ai::OpenrouterClient::Result.new(content: '{"text":"erro 539","quality":"good","issue":""}', model: 'm',
                                     prompt_tokens: 10, completion_tokens: 5, total_tokens: 15, cost_usd: 0.001)
  end

  before do
    attachment.file.attach(io: StringIO.new('fake'), filename: 'a.mp3', content_type: 'audio/mpeg')
    attachment.save!
    allow(Ai::Settings).to receive(:effective_model).and_return('m')
  end

  it 'analisa uma vez e reaproveita o cache na segunda chamada (sem custo)' do
    allow(client).to receive(:chat).and_return(result)
    analyzer = described_class.new(conversation: conversation, client: client)

    first = analyzer.call
    second = analyzer.call

    expect(client).to have_received(:chat).once
    expect(first.first).to include(text: 'erro 539', cached: false)
    expect(second.first).to include(text: 'erro 539', cached: true)
    expect(AiUsageLog.where(cache_hit: true).sum(:cost_usd)).to eq(0)
    expect(AiUsageLog.where(cache_hit: true).pluck(:model)).to eq(['m']) # reaproveitado, mas atribuído ao modelo que leu
  end

  it 'sinaliza áudio de má qualidade' do
    bad = result.dup.tap { |r| r.content = '{"text":"","quality":"unintelligible","issue":"ruído"}' }
    allow(client).to receive(:chat).and_return(bad)

    expect(described_class.new(conversation: conversation, client: client).call.first[:quality]).to eq('unintelligible')
  end

  it 'não cacheia erros do provedor' do
    allow(client).to receive(:chat).and_raise(Ai::Error, 'boom')

    described_class.new(conversation: conversation, client: client).call
    expect(attachment.reload.meta['ai_analysis']).to be_blank
  end
end
