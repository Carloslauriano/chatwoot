# frozen_string_literal: true

FactoryBot.define do
  factory :ai_feedback do
    account
    conversation { association :conversation, account: account }
    user { association :user, account: account }
    analysis_at { Time.zone.now.change(usec: 0) }
    helpful { true }
  end
end
