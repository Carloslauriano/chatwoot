# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ai::McpClient do
  let(:account) { create(:account) }
  let(:server) { account.ai_mcp_servers.create!(name: 'Solop', url: 'https://mcp.example.com/mcp', auth_token: 'tok') }
  let(:init) { { jsonrpc: '2.0', id: 'init', result: { protocolVersion: '2025-03-26' } }.to_json }
  let(:tools) { { jsonrpc: '2.0', id: 1, result: { tools: [{ name: 'buscar', inputSchema: {} }] } } }

  before do
    stub_request(:post, server.url).with { |r| r.body.include?('"initialize"') }
                                   .to_return(status: 200, body: init, headers: { 'Content-Type' => 'application/json' })
    stub_request(:post, server.url).with { |r| r.body.include?('notifications/initialized') }.to_return(status: 202, body: '')
  end

  it 'lista as ferramentas (JSON) e marca o servidor como ok' do
    stub_request(:post, server.url).with { |r| r.body.include?('tools/list') }
                                   .to_return(status: 200, body: tools.to_json, headers: { 'Content-Type' => 'application/json' })

    expect(described_class.new(server).test!).to eq(1)
    expect(server.reload).to have_attributes(last_status: 'ok', tools_count: 1)
  end

  it 'entende resposta SSE em tools/call' do
    payload = { jsonrpc: '2.0', id: 1, result: { content: [{ type: 'text', text: 'solução X' }] } }.to_json
    stub_request(:post, server.url).with { |r| r.body.include?('tools/call') }
                                   .to_return(status: 200, body: "event: message\ndata: #{payload}\n\n",
                                              headers: { 'Content-Type' => 'text/event-stream' })

    expect(described_class.new(server).call('buscar', { consulta: 'x' })).to eq('solução X')
  end

  it 'expõe as instructions do initialize' do
    body = { jsonrpc: '2.0', id: 'init', result: { protocolVersion: '2025-03-26', instructions: 'Hoje é 11/12/2026.' } }.to_json
    stub_request(:post, server.url).with { |r| r.body.include?('"initialize"') }
                                   .to_return(status: 200, body: body, headers: { 'Content-Type' => 'application/json' })

    expect(described_class.new(server).instructions).to eq('Hoje é 11/12/2026.')
  end

  it 'guarda o erro quando o servidor falha' do
    stub_request(:post, server.url).with { |r| r.body.include?('tools/list') }.to_return(status: 401, body: '')

    expect { described_class.new(server).test! }.to raise_error(Ai::Error)
    expect(server.reload.last_status).to eq('error')
  end
end
