# frozen_string_literal: true

# O fato contabil (venda, pagamento, estorno...). As partidas ficam em ledger_entries.
class CreateLedgerTransactions < ActiveRecord::Migration[8.1]
  def change
    create_table :ledger_transactions do |t|
      t.references :owner, polymorphic: true, index: false
      t.string :status, null: false, default: 'posted' # pending, posted, voided
      t.boolean :closing, null: false, default: false # encerramento do exercicio (fora do DRE)
      t.datetime :occurred_at, null: false # competencia
      t.datetime :posted_at
      t.datetime :voided_at
      t.text :description # cifrado
      t.text :metadata # JSON cifrado
      t.references :source, polymorphic: true # o que gerou (pagamento, pedido...)
      t.references :created_by, polymorphic: true # quem lancou
      t.references :reversal_of, foreign_key: { to_table: :ledger_transactions }, index: { unique: true }
      t.string :idempotency_key
      t.timestamps
    end

    add_index :ledger_transactions, %i[owner_type owner_id occurred_at]
    add_index :ledger_transactions, %i[owner_type owner_id idempotency_key],
              unique: true, nulls_not_distinct: true, where: 'idempotency_key IS NOT NULL',
              name: 'index_ledger_transactions_idempotency'
    add_index :ledger_transactions, %i[owner_type owner_id], where: "status = 'pending'",
                                                             name: 'index_ledger_transactions_pending'
  end
end
