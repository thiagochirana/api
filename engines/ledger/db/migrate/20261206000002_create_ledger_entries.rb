# frozen_string_literal: true

class CreateLedgerEntries < ActiveRecord::Migration[8.1]
  def change
    create_table :ledger_entries do |t|
      t.references :account, null: false, foreign_key: { to_table: :ledger_accounts }
      t.string :direction, null: false # inflow (entrada) ou outflow (saida)
      t.bigint :amount_cents, null: false # sempre positivo; o sentido vem de direction
      t.string :currency, null: false
      t.bigint :balance_after_cents, null: false # saldo da conta logo depois deste lancamento

      t.string :category # livre: vendas, impostos, fornecedores...
      t.text :description # cifrado (encrypts)
      t.text :metadata # JSON cifrado
      t.datetime :occurred_at, null: false # data de competencia/caixa (pode ser retroativa)

      t.references :source, polymorphic: true # o que gerou o lancamento (pagamento, pedido...)
      t.references :reversal_of, foreign_key: { to_table: :ledger_entries }, index: { unique: true }
      t.uuid :transfer_id # liga a saida e a entrada de uma transferencia
      t.string :idempotency_key

      t.datetime :created_at, null: false # lancamentos sao imutaveis: sem updated_at
    end

    add_index :ledger_entries, %i[account_id occurred_at]
    add_index :ledger_entries, :transfer_id
    add_index :ledger_entries, %i[account_id idempotency_key], unique: true, where: 'idempotency_key IS NOT NULL'
    add_index :ledger_entries, %i[account_id category]
    add_check_constraint :ledger_entries, 'amount_cents > 0', name: 'ledger_entries_amount_positive'
    add_check_constraint :ledger_entries, "direction IN ('inflow', 'outflow')", name: 'ledger_entries_direction'
  end
end
