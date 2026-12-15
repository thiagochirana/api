# frozen_string_literal: true

require 'rails'
require 'money-rails'
require 'ledger/version'
require 'ledger/errors'
require 'ledger/engine'

# Livro contabil generico em partidas dobradas: plano de contas em arvore,
# transacoes que sempre fecham em zero, fechamento de periodo, DRE e balanco.
# Valores sao Money (money-rails), guardados em centavos.
#
#   Ledger.post!(description: 'Venda #42', source: pedido) do |t|
#     t.debit  caixa,  150
#     t.credit vendas, 150
#   end
#   caixa.inflow!(150, from: vendas)                     # o mesmo, em uma linha
#   caixa.balance                                        # => Money
#   Ledger::Reports::IncomeStatement.new(owner: loja, from:, to:).net_income
module Ledger
  # Moeda das contas novas (padrao: Money.default_currency, do money-rails).
  mattr_accessor :default_currency

  # Todo livro tem dono (empresa, loja, usuario...): sem dono, dados de clientes
  # diferentes cairiam no mesmo livro. true libera o livro global (owner: nil),
  # para apps de um cliente so.
  mattr_accessor :allow_global_book, default: false

  class << self
    def configure
      yield self
    end

    def currency
      (default_currency || Money.default_currency).to_s.upcase
    end

    # Converte para Money na moeda informada, sem arredondar:
    #   Ledger.to_money(99.9)  /  Ledger.to_money('10.50')  /  Ledger.to_money(Money.from_amount(5))
    # Mais casas decimais que a moeda permite (10.005 em BRL) e ArgumentError.
    def to_money(value, currency = self.currency)
      currency = Money::Currency.wrap(currency)
      return checked_currency(value, currency) if value.is_a?(Money)

      cents = BigDecimal(value.to_s) * currency.subunit_to_unit
      raise ArgumentError, "#{value} tem mais casas decimais que #{currency.iso_code} permite" unless cents.frac.zero?

      Money.new(cents.to_i, currency)
    end

    # Grava uma transacao em partidas dobradas (ver Ledger::Posting).
    def post!(**)
      posting = Posting.new(**)
      yield posting if block_given?
      posting.post!
    end

    # Move `amount` de `from` para `to` (debita `to`, credita `from`).
    def transfer(from:, to:, amount:, **)
      post!(**) do |t|
        t.debit to, amount
        t.credit from, amount
      end
    end

    # Fecha o periodo ate `through` (inclusive): nada mais e lancado nele.
    def close_period!(owner:, through:, closed_by: nil)
      Closing.close_period!(owner:, through:, closed_by:)
    end

    # Zera receitas e despesas do exercicio contra `retained_earnings` e fecha o periodo.
    def close_fiscal_year!(owner:, year_end:, retained_earnings:, closed_by: nil)
      Closing.close_fiscal_year!(owner:, year_end:, retained_earnings:, closed_by:)
    end

    # [owner_type, owner_id] de um model (ou [nil, nil] no livro global).
    def owner_ref(owner)
      return [owner.class.polymorphic_name, owner.id] if owner
      raise ArgumentError, 'informe o dono do livro (owner:) ou ative Ledger.allow_global_book' unless allow_global_book

      [nil, nil]
    end

    private

    def checked_currency(money, currency)
      return money if money.currency == currency

      raise CurrencyMismatch, "valor em #{money.currency.iso_code}, esperado #{currency.iso_code}"
    end
  end
end
