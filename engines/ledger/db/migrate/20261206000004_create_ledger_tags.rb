# frozen_string_literal: true

# Dimensoes que cruzam o plano de contas: centro de custo, loja, projeto...
class CreateLedgerTags < ActiveRecord::Migration[8.1]
  def change
    create_table :ledger_tags do |t|
      t.references :owner, polymorphic: true, index: false
      t.string :dimension, null: false
      t.string :value, null: false
      t.timestamps
    end
    add_index :ledger_tags, %i[owner_type owner_id dimension value], unique: true, nulls_not_distinct: true,
                                                                     name: 'index_ledger_tags_uniqueness'

    create_table :ledger_transaction_tags do |t|
      t.references :transaction, null: false, foreign_key: { to_table: :ledger_transactions }, index: false
      t.references :tag, null: false, foreign_key: { to_table: :ledger_tags }
    end
    add_index :ledger_transaction_tags, %i[transaction_id tag_id], unique: true
  end
end
