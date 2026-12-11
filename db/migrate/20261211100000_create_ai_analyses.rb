class CreateAiAnalyses < ActiveRecord::Migration[7.1]
  def change
    create_table :ai_analyses do |t|
      t.references :account, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :conversation, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: true, foreign_key: { on_delete: :nullify }
      t.string :trigger, null: false, default: 'manual'
      t.string :status, null: false
      t.string :erp_version
      t.text :extra_text
      t.string :context_hash
      t.boolean :reused, null: false, default: false
      t.jsonb :result, null: false, default: {}
      t.jsonb :attachments, null: false, default: []
      t.string :error
      t.timestamps
    end

    add_index :ai_analyses, [:conversation_id, :created_at]
    add_index :ai_analyses, [:account_id, :created_at]
  end
end
