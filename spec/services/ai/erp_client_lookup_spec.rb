# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ai::ErpClientLookup do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account, additional_attributes: { 'company_name' => '163' }) }
  let(:url) { %r{\Ahttp://ramnuvem\.com:7777/ram/xdados/AtivacaoFunc/ListarClientes\?.*TXT=163} }

  def fdbs(*rows)
    { FDBS: { Manager: { TableList: [{ RowList: rows.map { |r| { Original: r } } }] } } }.to_json
  end

  before do
    allow(Ai::Settings).to receive(:erp_lookup_base_url).and_return('http://ramnuvem.com:7777')
    allow(Rails.cache).to receive(:fetch).and_yield
  end

  it 'devolve a versão do cliente com o código exato' do
    stub_request(:get, url).to_return(status: 200, body: fdbs({ CODIGO: 1163, VERSAO: '17.0.0.1' }, { CODIGO: 163, VERSAO: '18.0.3.6' }))

    expect(described_class.new(contact).version).to eq('18.0.3.6')
  end

  it 'devolve nil quando o cliente não está no cadastro' do
    stub_request(:get, url).to_return(status: 200, body: fdbs({ CODIGO: 1163, VERSAO: '17.0.0.1' }))

    expect(described_class.new(contact).version).to be_nil
  end

  it 'devolve nil quando o servidor RAM não responde' do
    stub_request(:get, url).to_timeout

    expect(described_class.new(contact).version).to be_nil
  end

  it 'não consulta quando company_name não é um código numérico' do
    contact.update!(additional_attributes: { 'company_name' => 'Padaria do Zé' })

    expect(described_class.new(contact).version).to be_nil
    expect(a_request(:get, /ramnuvem/)).not_to have_been_made
  end

  it 'acha a versão escrita pelo atendente' do
    expect(described_class.version_in_text('cliente está na 18.0.3.6, NF-e rejeitada')).to eq('18.0.3.6')
    expect(described_class.version_in_text('rejeição 539')).to be_nil
  end
end
