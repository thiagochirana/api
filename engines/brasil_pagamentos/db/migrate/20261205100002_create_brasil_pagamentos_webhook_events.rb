# frozen_string_literal: true

class CreateBrasilPagamentosWebhookEvents < ActiveRecord::Migration[8.1]
  def change
    create_table :brasil_pagamentos_webhook_events do |t|
      t.string :gateway, null: false
      t.string :event_key, null: false
      t.string :topic
      t.string :action
      t.json :resource_ids, null: false, default: []
      t.references :payment, foreign_key: { to_table: :brasil_pagamentos_payments, on_delete: :nullify }
      t.text :payload # JSON cifrado (encrypts)
      t.datetime :processed_at

      t.timestamps
    end

    add_index :brasil_pagamentos_webhook_events, %i[gateway event_key],
              unique: true, name: 'index_brasil_pagamentos_webhook_events_uniqueness'
  end
end
