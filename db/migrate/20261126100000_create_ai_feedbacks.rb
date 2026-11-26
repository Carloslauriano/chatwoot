class CreateAiFeedbacks < ActiveRecord::Migration[7.1]
  def change
    create_table :ai_feedbacks do |t|
      t.references :account, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :conversation, null: false, index: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :analysis_at, null: false
      t.boolean :helpful, null: false
      t.timestamps
    end

    add_index :ai_feedbacks, [:account_id, :created_at]
    add_index :ai_feedbacks, [:conversation_id, :user_id, :analysis_at], unique: true, name: 'index_ai_feedbacks_unique_vote'
  end
end
