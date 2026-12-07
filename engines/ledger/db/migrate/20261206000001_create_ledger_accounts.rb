# frozen_string_literal: true

class CreateLedgerAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :ledger_accounts do |t|
      t.string :name, null: false
      t.references :owner, polymorphic: true # empresa, usuario, loja... (opcional)
      t.string :currency, null: false, default: 'BRL'
      # Saldo atual, mantido pelos lancamentos (sob lock da conta). Nunca edite direto.
      t.bigint :balance_cents, null: false, default: 0
      t.boolean :allow_negative_balance, null: false, default: false
      t.timestamps
    end

    # Nome unico por dono (contas sem dono tambem nao repetem nome).
    add_index :ledger_accounts, %i[owner_type owner_id name], unique: true, nulls_not_distinct: true
  end
end
