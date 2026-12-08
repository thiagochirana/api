# frozen_string_literal: true

module Ledger
  # Uma partida: valor com sinal em uma conta (debito +, credito -).
  # Imutavel; criada so por Ledger.post!.
  class Entry < ApplicationRecord
    belongs_to :ledger_transaction, class_name: 'Ledger::Transaction', foreign_key: :transaction_id,
                                    inverse_of: :entries
    belongs_to :account, inverse_of: :entries

    monetize :amount_cents, with_model_currency: :currency, numericality: { other_than: 0 }

    scope :debits, -> { where(amount_cents: 1..) }
    scope :credits, -> { where(amount_cents: ..-1) }

    def readonly?
      persisted? || super
    end

    def debit?
      amount.positive?
    end

    def credit?
      amount.negative?
    end

    # Efeito no saldo natural da conta (positivo = aumentou o saldo).
    def natural_amount
      amount * account.sign
    end
  end
end
