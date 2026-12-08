# frozen_string_literal: true

# Livro de cada dono (trava e data de fechamento), historico de fechamentos
# e o saldo de cada conta no fim de cada periodo fechado.
class CreateLedgerBooksAndClosings < ActiveRecord::Migration[8.1]
  def change
    create_table :ledger_books do |t|
      t.references :owner, polymorphic: true, index: false
      t.datetime :closed_until # exclusivo: nada com occurred_at < closed_until entra mais
      t.timestamps
    end
    add_index :ledger_books, %i[owner_type owner_id], unique: true, nulls_not_distinct: true

    create_table :ledger_periods do |t|
      t.references :book, null: false, foreign_key: { to_table: :ledger_books }, index: false
      t.datetime :closed_until, null: false
      t.datetime :closed_at, null: false
      t.references :closed_by, polymorphic: true
      t.timestamps
    end
    add_index :ledger_periods, %i[book_id closed_until], unique: true

    create_table :ledger_balance_snapshots do |t|
      t.references :account, null: false, foreign_key: { to_table: :ledger_accounts }, index: false
      t.datetime :as_of, null: false # saldo das partidas com occurred_at < as_of
      t.bigint :balance_cents, null: false # bruto (debito +, credito -), so transacoes efetivadas
      t.string :currency, null: false # moeda da conta (money-rails)
      t.datetime :created_at, null: false
    end
    add_index :ledger_balance_snapshots, %i[account_id as_of], unique: true
  end
end
