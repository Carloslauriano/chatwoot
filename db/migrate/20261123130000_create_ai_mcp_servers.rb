class CreateAiMcpServers < ActiveRecord::Migration[7.1]
  def change
    create_table :ai_mcp_servers do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :name, null: false
      t.string :url, null: false
      t.text :auth_token
      t.boolean :enabled, null: false, default: true
      t.string :last_status
      t.text :last_error
      t.datetime :last_tested_at
      t.integer :tools_count
      t.timestamps
    end
  end
end
