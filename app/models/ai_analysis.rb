# == Schema Information
#
# Table name: ai_analyses
#
#  id              :bigint           not null, primary key
#  attachments     :jsonb            not null
#  context_hash    :string
#  erp_version     :string
#  error           :string
#  extra_text      :text
#  result          :jsonb            not null
#  reused          :boolean          default(FALSE), not null
#  status          :string           not null
#  trigger         :string           default("manual"), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  conversation_id :bigint           not null
#  user_id         :bigint
#
# Indexes
#
#  index_ai_analyses_on_account_id_and_created_at       (account_id,created_at)
#  index_ai_analyses_on_conversation_id_and_created_at  (conversation_id,created_at)
#  index_ai_analyses_on_user_id                         (user_id)
#
# Histórico das análises de IA de uma conversa (uma linha por execução).
# additional_attributes['ai_analysis'] da conversa continua guardando só a última, que é a que o painel mostra.
class AiAnalysis < ApplicationRecord
  TRIGGERS = %w[manual auto_idle auto_agent_reply].freeze
  AUTO_TRIGGERS = %w[auto_idle auto_agent_reply].freeze

  belongs_to :account
  belongs_to :conversation
  belongs_to :user, optional: true

  validates :trigger, inclusion: { in: TRIGGERS }
  validates :status, inclusion: { in: %w[done error] }

  scope :automatic, -> { where(trigger: AUTO_TRIGGERS) }
  scope :recent_first, -> { order(created_at: :desc) }

  def summary_entry
    { id: id, at: created_at.iso8601, trigger: trigger, status: status, erp_version: erp_version, reused: reused,
      summary: result['summary'].to_s, steps_count: Array(result['steps']).size, error: error }
  end
end
