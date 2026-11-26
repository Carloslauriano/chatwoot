# frozen_string_literal: true

require 'rails_helper'

RSpec.describe AiFeedback do
  describe 'validations' do
    it { is_expected.to belong_to(:account) }
    it { is_expected.to belong_to(:conversation) }
    it { is_expected.to belong_to(:user) }
    it { is_expected.to validate_presence_of(:analysis_at) }
  end

  it 'aceita só true ou false em helpful' do
    expect(build(:ai_feedback, helpful: nil)).not_to be_valid
    expect(build(:ai_feedback, helpful: false)).to be_valid
  end

  it 'permite um único voto por agente na mesma análise' do
    vote = create(:ai_feedback)
    duplicate = build(:ai_feedback, account: vote.account, conversation: vote.conversation, user: vote.user, analysis_at: vote.analysis_at)

    expect(duplicate).not_to be_valid
  end

  it 'permite votar de novo numa análise nova da mesma conversa' do
    vote = create(:ai_feedback)
    next_analysis = build(:ai_feedback, account: vote.account, conversation: vote.conversation, user: vote.user,
                                        analysis_at: vote.analysis_at + 1.hour)

    expect(next_analysis).to be_valid
  end
end
