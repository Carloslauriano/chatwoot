# Versão do ERP RAM instalada no cliente, para a IA passar `versao_cliente` ao MCP do Solop.
# O código do cliente fica em contact.additional_attributes['company_name'] (ex.: "163"); a versão sai do
# cadastro de ativação do servidor RAM (mesma consulta que o Solop faz em ramClientes.ts).
# Nunca levanta erro: sem código, sem cadastro ou servidor fora do ar => nil.
module Ai
  class ErpClientLookup
    PATH = '/ram/xdados/AtivacaoFunc/ListarClientes'.freeze
    CACHE_TTL = 1.hour
    VERSION_FORMAT = /\A\d+(\.\d+){1,3}\z/

    # Versão escrita pelo atendente em "Informação adicional" (ex.: "cliente na 18.0.3.6").
    def self.version_in_text(text)
      text.to_s[/\b\d+\.\d+\.\d+\.\d+\b/]
    end

    def initialize(contact)
      @contact = contact
    end

    def code
      raw = @contact&.additional_attributes&.dig('company_name').to_s.strip
      raw.match?(/\A\d+\z/) ? raw.to_i : nil
    end

    def version
      return if code.nil?

      Rails.cache.fetch("ai/erp_client_version/#{code}", expires_in: CACHE_TTL, skip_nil: true) { fetch_version }
    end

    private

    def fetch_version
      response = connection.get(PATH, TXT: code.to_s, Status: '', Ordenar: '', TipoOrdenacao: '')
      return unless response.success?

      row = rows(JSON.parse(response.body.to_s)).find { |r| r['CODIGO'].to_i == code }
      value = row&.dig('VERSAO').to_s.strip
      value.match?(VERSION_FORMAT) ? value : nil
    rescue Faraday::Error, JSON::ParserError => e
      Rails.logger.warn("[Ai::ErpClientLookup] #{code}: #{e.class.name}")
      nil
    end

    # Formato FireDAC (FDBS) do XData: FDBS.Manager.TableList[0].RowList[].Original
    def rows(json)
      Array(json.dig('FDBS', 'Manager', 'TableList')&.first&.dig('RowList')).filter_map { |r| r['Original'] }
    end

    def connection
      Faraday.new(url: Ai::Settings.erp_lookup_base_url) do |f|
        f.headers['Accept'] = 'application/json'
        f.options.open_timeout = 3
        f.options.timeout = 5
      end
    end
  end
end
