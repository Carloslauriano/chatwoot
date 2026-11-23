class AddDetailsToAiUsageLogs < ActiveRecord::Migration[7.1]
  def change
    add_column :ai_usage_logs, :query, :text
    add_column :ai_usage_logs, :results_count, :integer
    add_column :ai_usage_logs, :duration_ms, :integer
  end
end
