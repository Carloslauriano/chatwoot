# == Schema Information
#
# Table name: ai_usage_logs
#
#  id                :bigint           not null, primary key
#  cache_hit         :boolean          default(FALSE), not null
#  completion_tokens :integer          default(0), not null
#  cost_usd          :decimal(16, 10)  default(0.0), not null
#  error             :text
#  feature           :string           not null
#  model             :string
#  prompt_tokens     :integer          default(0), not null
#  status            :string           default("ok"), not null
#  total_tokens      :integer          default(0), not null
#  created_at        :datetime         not null
#  account_id        :bigint           not null
#  attachment_id     :bigint
#  conversation_id   :bigint
#  duration_ms       :integer
#  query             :text
#  results_count     :integer
#  user_id           :bigint
#
# Indexes
#
#  index_ai_usage_logs_on_account_id                 (account_id)
#  index_ai_usage_logs_on_account_id_and_created_at  (account_id,created_at)
#  index_ai_usage_logs_on_account_id_and_feature     (account_id,feature)
#
class AiUsageLog < ApplicationRecord
  FEATURES = %w[audio image analysis search mcp solop].freeze

  belongs_to :account
  belongs_to :user, optional: true

  validates :feature, inclusion: { in: FEATURES }

  scope :between, lambda { |from, to|
    where(created_at: from.beginning_of_day..to.end_of_day)
  }
end
