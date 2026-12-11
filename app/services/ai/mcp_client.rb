# Cliente MCP mínimo (Streamable HTTP, JSON-RPC 2.0): initialize, tools/list e tools/call.
# Aceita resposta em JSON ou em SSE (text/event-stream).
module Ai
  class McpClient
    PROTOCOL = '2025-03-26'.freeze
    MAX_RESULT_CHARS = 6000

    def initialize(server)
      @server = server
      @session_id = nil
      @initialized = false
    end

    def tools
      @tools ||= rpc('tools/list').fetch('tools', [])
    end

    # Texto "instructions" que o servidor devolve no initialize (regras de uso das ferramentas, data de hoje etc.).
    def instructions
      ensure_initialized
      @instructions.to_s
    end

    # Texto do resultado, já truncado para não inflar o prompt.
    def call(tool, arguments)
      result = rpc('tools/call', name: tool, arguments: arguments || {})
      text = Array(result['content']).filter_map { |c| c['text'] }.join("\n").presence || result.to_json
      raise Ai::Error, text.truncate(300) if result['isError']

      text.truncate(MAX_RESULT_CHARS)
    end

    # Usado pelo botão "Testar" da aba MCP. Atualiza o status do servidor.
    def test!
      count = tools.size
      @server.update!(last_status: 'ok', last_error: nil, last_tested_at: Time.current, tools_count: count)
      count
    rescue Ai::Error => e
      @server.update!(last_status: 'error', last_error: e.message.truncate(300), last_tested_at: Time.current)
      raise
    end

    private

    def rpc(method, params = nil)
      ensure_initialized unless method == 'initialize'
      body = { jsonrpc: '2.0', id: SecureRandom.hex(4), method: method }
      body[:params] = params if params
      parse(post(body)).fetch('result') { raise Ai::Error, 'MCP returned no result' }
    end

    def ensure_initialized
      return if @initialized

      response = post(jsonrpc_init)
      @instructions = parse(response).dig('result', 'instructions')
      @session_id = response.headers['mcp-session-id']
      post({ jsonrpc: '2.0', method: 'notifications/initialized' })
      @initialized = true
    end

    def jsonrpc_init
      { jsonrpc: '2.0', id: 'init', method: 'initialize',
        params: { protocolVersion: PROTOCOL, capabilities: {}, clientInfo: { name: 'chatwoot', version: '1' } } }
    end

    def post(body)
      connection.post do |req|
        req.headers['Mcp-Session-Id'] = @session_id if @session_id
        req.body = body.to_json
      end
    rescue Faraday::Error => e
      raise Ai::Error, "Could not reach MCP server (#{e.class.name.demodulize})"
    end

    def connection
      @connection ||= Faraday.new(url: @server.url) do |f|
        f.headers['Content-Type'] = 'application/json'
        f.headers['Accept'] = 'application/json, text/event-stream'
        f.headers['Authorization'] = "Bearer #{@server.auth_token}" if @server.auth_token.present?
        f.options.open_timeout = 5
        f.options.timeout = 30
      end
    end

    def parse(response)
      raise Ai::Error, "MCP server error (#{response.status})" unless response.success?

      raw = response.body.to_s
      return {} if raw.blank?

      payload = response.headers['content-type'].to_s.include?('event-stream') ? sse_payload(raw) : raw
      json = JSON.parse(payload)
      raise Ai::Error, json.dig('error', 'message').to_s.truncate(300) if json['error']

      json
    rescue JSON::ParserError
      raise Ai::Error, 'MCP server returned an invalid response'
    end

    def sse_payload(raw)
      raw.lines.filter_map { |l| l.delete_prefix('data:').strip if l.start_with?('data:') }.last.to_s
    end
  end
end
