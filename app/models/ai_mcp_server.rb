# == Schema Information
#
# Table name: ai_mcp_servers
#
#  id             :bigint           not null, primary key
#  auth_token     :text
#  enabled        :boolean          default(TRUE), not null
#  last_error     :text
#  last_status    :string
#  last_tested_at :datetime
#  name           :string           not null
#  tools_count    :integer
#  url            :string           not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  account_id     :bigint           not null
#
# Indexes
#
#  index_ai_mcp_servers_on_account_id  (account_id)
#
# Servidores MCP (Streamable HTTP) que a IA da conversa pode consultar antes de recorrer ao fórum.
class AiMcpServer < ApplicationRecord
  belongs_to :account

  encrypts :auth_token if Chatwoot.encryption_configured?

  validates :name, presence: true, length: { maximum: 80 }
  validates :url, presence: true, format: { with: %r{\Ahttps?://\S+\z}, message: 'must be an http(s) URL' }

  scope :enabled, -> { where(enabled: true) }
end
