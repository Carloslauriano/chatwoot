# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ai::SolutionSearcher do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account, additional_attributes: { 'company_name' => '163' }) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:client) { instance_double(Ai::OpenrouterClient) }
  let(:final_json) do
    { summary: 'NF-e rejeitada', problems: ['rejeição 539'], probable_cause: '', steps: ['Atualize o ERP.'], sources: [],
      sufficient: true }.to_json
  end
  let(:mcp) { instance_double(Ai::McpClient) }
  let(:lookup) { instance_double(Ai::ErpClientLookup, code: 163, version: '18.0.3.6') }
  let(:tool_name) { "mcp#{account.ai_mcp_servers.first.id}__buscar_correcoes_versao" }

  def result(content: nil, tool_calls: [])
    Ai::OpenrouterClient::Result.new(content: content, model: 'm', prompt_tokens: 1, completion_tokens: 1, total_tokens: 2, cost_usd: 0,
                                     tool_calls: tool_calls, message: { 'role' => 'assistant', 'content' => nil, 'tool_calls' => tool_calls })
  end

  before do
    create(:message, conversation: conversation, account: account, inbox: conversation.inbox, message_type: :incoming,
                     content: 'Nota rejeitada com 539')
    account.ai_mcp_servers.create!(name: 'Solop', url: 'https://mcp.example.com/mcp')
    allow(Ai::Settings).to receive_messages(effective_model: 'm', forum_search_enabled?: false)
    allow(Ai::ErpClientLookup).to receive(:new).and_return(lookup)
    allow(Ai::McpClient).to receive(:new).and_return(mcp)
    allow(mcp).to receive_messages(tools: [{ 'name' => 'buscar_correcoes_versao', 'description' => 'correções',
                                             'inputSchema' => { 'type' => 'object' } }],
                                   instructions: 'Pergunte a versão do ERP.')
    allow(mcp).to receive(:call).and_return('Corrigido na 18.0.4.0')
  end

  it 'manda versão, data e instruções do MCP ao modelo e completa versao_cliente na ferramenta' do
    call = { 'id' => 'c1', 'function' => { 'name' => tool_name, 'arguments' => '{"consulta":"539"}' } }
    calls = []
    allow(client).to receive(:chat) do |**kwargs|
      calls << kwargs[:messages].deep_dup
      calls.size == 1 ? result(tool_calls: [call]) : result(content: final_json)
    end

    answer = described_class.new(conversation: conversation, analyses: [], client: client).call

    system, user = calls.first
    expect(system[:content]).to include('Pergunte a versão do ERP.', 'Data de hoje:')
    expect(user[:content]).to include('Cliente: código 163 — versão do ERP 18.0.3.6')
    expect(mcp).to have_received(:call).with('buscar_correcoes_versao', hash_including('versao_cliente' => '18.0.3.6'))
    expect(answer).to include('erp_version' => '18.0.3.6', 'client_code' => 163, 'needs_erp_version' => false)
  end

  it 'prefere a versão informada pelo atendente' do
    allow(client).to receive(:chat).and_return(result(content: final_json))

    answer = described_class.new(conversation: conversation, analyses: [], extra_text: 'está na 18.0.2.27', client: client).call

    expect(answer['erp_version']).to eq('18.0.2.27')
  end

  it 'sinaliza needs_erp_version quando consultou correções sem saber a versão' do
    allow(lookup).to receive(:version).and_return(nil)
    call = { 'id' => 'c1', 'function' => { 'name' => tool_name, 'arguments' => '{}' } }
    responses = [result(tool_calls: [call]), result(content: final_json)]
    allow(client).to receive(:chat) { responses.shift }

    answer = described_class.new(conversation: conversation, analyses: [], client: client).call

    expect(answer).to include('erp_version' => nil, 'needs_erp_version' => true)
  end
end
