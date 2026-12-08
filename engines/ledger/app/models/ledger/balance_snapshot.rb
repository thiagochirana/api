# frozen_string_literal: true

module Ledger
  # Saldo bruto de uma conta no fim de um periodo fechado (gerado no fechamento).
  class BalanceSnapshot < ApplicationRecord
    belongs_to :account

    monetize :balance_cents, with_model_currency: :currency

    validates :as_of, presence: true
  end
end
