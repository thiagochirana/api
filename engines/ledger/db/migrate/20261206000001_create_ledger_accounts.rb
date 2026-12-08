# frozen_string_literal: true

# Plano de contas em arvore (qualquer profundidade): cada conta aponta para a mae.
class CreateLedgerAccounts < ActiveRecord::Migration[8.1]
  def change
    create_table :ledger_accounts do |t|
      t.references :owner, polymorphic: true, index: false # empresa, loja... (opcional)
      t.references :parent, foreign_key: { to_table: :ledger_accounts } # nulo = raiz
      t.string :name, null: false
      t.string :code # codigo contabil livre (ex.: 3.1.01)
      t.string :kind, null: false # asset, liability, equity, revenue, expense
      t.string :currency, null: false, default: 'BRL'
      t.string :dre_line # linha do DRE; nulo = herda da mae
      t.integer :position, null: false, default: 0 # ordem entre as irmas
      t.boolean :allow_negative_balance, null: false, default: true
      t.datetime :archived_at
      t.timestamps
    end

    add_index :ledger_accounts, %i[owner_type owner_id parent_id name], unique: true, nulls_not_distinct: true,
                                                                        name: 'index_ledger_accounts_sibling_names'
    add_index :ledger_accounts, %i[owner_type owner_id code], unique: true, nulls_not_distinct: true,
                                                              where: 'code IS NOT NULL',
                                                              name: 'index_ledger_accounts_codes'
  end
end
