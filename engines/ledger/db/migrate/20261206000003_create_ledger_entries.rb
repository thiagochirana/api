# frozen_string_literal: true

# Partidas: cada transacao tem 2+ e a soma (por moeda) e zero. Debito +, credito -.
class CreateLedgerEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :ledger_entries do |t|
      t.references :transaction, null: false, foreign_key: { to_table: :ledger_transactions }
      t.references :account, null: false, foreign_key: { to_table: :ledger_accounts }, index: false
      t.bigint :amount_cents, null: false
      t.string :currency, null: false
      t.datetime :occurred_at, null: false # copia da transacao, para indexar por conta e data
      t.datetime :created_at, null: false # imutavel: sem updated_at
    end

    add_index :ledger_entries, %i[account_id occurred_at id]
  end
end
