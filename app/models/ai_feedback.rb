# == Schema Information
#
# Table name: ai_feedbacks
#
#  id              :bigint           not null, primary key
#  analysis_at     :datetime         not null
#  helpful         :boolean          not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  account_id      :bigint           not null
#  conversation_id :bigint           not null
#  user_id         :bigint           not null
#
# Indexes
#
#  index_ai_feedbacks_on_account_id_and_created_at  (account_id,created_at)
#  index_ai_feedbacks_on_user_id                    (user_id)
#  index_ai_feedbacks_unique_vote                   (conversation_id,user_id,analysis_at) UNIQUE
#
# Voto "foi útil?" de um agente numa análise de IA da conversa.
# A análise é identificada por `analysis_at` (= ai_analysis['at']).
class AiFeedback < ApplicationRecord
  belongs_to :account
  belongs_to :conversation
  belongs_to :user

  validates :analysis_at, presence: true
  validates :helpful, inclusion: { in: [true, false] }
  validates :user_id, uniqueness: { scope: [:conversation_id, :analysis_at] }

  scope :between, lambda { |from, to|
    where(created_at: from.beginning_of_day..to.end_of_day)
  }
end
