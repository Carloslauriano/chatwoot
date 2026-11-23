# Lista de MCPs que a IA pode consultar (somente administrador). O token nunca volta em claro.
class Api::V1::Accounts::AiMcpServersController < Api::V1::Accounts::BaseController
  before_action :fetch_server, only: [:update, :destroy, :test]
  before_action :check_authorization

  def index
    render json: Current.account.ai_mcp_servers.order(:id).map { |s| present(s) }
  end

  def create
    server = Current.account.ai_mcp_servers.create!(server_params)
    render json: present(server), status: :created
  end

  def update
    attrs = server_params
    attrs.delete(:auth_token) if attrs[:auth_token].blank? || attrs[:auth_token].include?('…')
    @server.update!(attrs)
    render json: present(@server)
  end

  def destroy
    @server.destroy!
    head :no_content
  end

  def test
    count = Ai::McpClient.new(@server).test!
    render json: present(@server.reload).merge(ok: true, tools_count: count)
  rescue Ai::Error => e
    render json: present(@server.reload).merge(ok: false, error: e.message), status: :unprocessable_entity
  end

  private

  def fetch_server
    @server = Current.account.ai_mcp_servers.find(params[:id])
  end

  def server_params
    params.permit(:name, :url, :auth_token, :enabled)
  end

  def present(server)
    token = server.auth_token.to_s
    { id: server.id, name: server.name, url: server.url, enabled: server.enabled,
      token_masked: token.present? ? Ai::Settings.mask(token) : nil,
      last_status: server.last_status, last_error: server.last_error, last_tested_at: server.last_tested_at,
      tools_count: server.tools_count }
  end

  def check_authorization(_model = nil)
    authorize :ai_setting, :"#{action_name}?"
  end
end
