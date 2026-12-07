# frozen_string_literal: true

module Ledger
  # Uma conta do livro caixa (caixa da loja, conta bancaria, carteira...).
  #
  #   caixa.inflow!(150, description: 'Venda #42', category: 'vendas', source: pedido)
  #   caixa.outflow!(40, description: 'Frete')
  #   caixa.balance                                  # => Money
  #   caixa.summary(from: 1.month.ago)               # => { inflow:, outflow:, net: } em Money
  #
  # O saldo so muda por lancamentos; o saldo inicial e uma entrada.
  class Account < ApplicationRecord
    belongs_to :owner, polymorphic: true, optional: true
    has_many :entries, -> { order(:id) }, dependent: :restrict_with_exception, inverse_of: :account

    monetize :balance_cents, with_model_currency: :currency

    attribute :currency, default: -> { Ledger.currency }
    attr_readonly :currency

    normalizes :currency, with: ->(value) { value.to_s.strip.upcase }

    validates :name, presence: true, uniqueness: { scope: %i[owner_type owner_id] }
    validate :currency_known
    validate :starts_empty, on: :create

    # Opcoes (todas opcionais): description:, category:, occurred_at:, source:,
    # metadata:, idempotency_key: (repetir a chave devolve o lancamento ja gravado).
    def inflow!(amount, **)
      Posting.post!(self, direction: :inflow, amount:, **)
    end

    # Sem saldo suficiente: Ledger::InsufficientFunds (a menos que allow_negative_balance).
    def outflow!(amount, **)
      Posting.post!(self, direction: :outflow, amount:, **)
    end

    def transfer!(to:, amount:, **)
      Ledger.transfer(from: self, to:, amount:, **)
    end

    # Lancamentos por data do fato (occurred_at), para extrato.
    def statement(from: nil, to: nil)
      entries.occurred_between(from, to).reorder(:occurred_at, :id)
    end

    # Totais do periodo, em Money: { inflow:, outflow:, net: }.
    def summary(from: nil, to: nil)
      totals = entries.occurred_between(from, to).reorder(nil).group(:direction).sum(:amount_cents)
      inflow = money(totals.fetch('inflow', 0))
      outflow = money(totals.fetch('outflow', 0))
      { inflow:, outflow:, net: inflow - outflow }
    end

    # Saldo considerando so o que aconteceu ate `time` (lancamentos retroativos inclusos).
    def balance_at(time)
      summary(to: time)[:net]
    end

    def money(cents)
      Money.new(cents, currency)
    end

    private

    def currency_known
      errors.add(:currency, :inclusion) unless Money::Currency.find(currency)
    end

    def starts_empty
      errors.add(:balance_cents, :present) unless balance_cents.zero?
    end
  end
end
