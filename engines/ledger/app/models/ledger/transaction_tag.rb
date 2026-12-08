# frozen_string_literal: true

module Ledger
  class TransactionTag < ApplicationRecord
    belongs_to :ledger_transaction, class_name: 'Ledger::Transaction', foreign_key: :transaction_id,
                                    inverse_of: :transaction_tags
    belongs_to :tag
  end
end
