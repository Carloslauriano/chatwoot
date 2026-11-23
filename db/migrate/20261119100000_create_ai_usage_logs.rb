class CreateAiUsageLogs < ActiveRecord::Migration[7.1]
  def change
    create_table :ai_usage_logs do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.bigint :user_id
      t.bigint :conversation_id
      t.bigint :attachment_id
      t.string :feature, null: false
      t.string :model
      t.integer :prompt_tokens, null: false, default: 0
      t.integer :completion_tokens, null: false, default: 0
      t.integer :total_tokens, null: false, default: 0
      t.decimal :cost_usd, precision: 16, scale: 10, null: false, default: 0
      t.boolean :cache_hit, null: false, default: false
      t.string :status, null: false, default: 'ok'
      t.text :error
      t.datetime :created_at, null: false
    end
    add_index :ai_usage_logs, [:account_id, :created_at]
    add_index :ai_usage_logs, [:account_id, :feature]
  end
end
