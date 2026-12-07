# frozen_string_literal: true

require 'rails'
require 'money-rails'
require 'securerandom'
require 'ledger/version'
require 'ledger/errors'
require 'ledger/engine'

# Livro caixa: entradas e saidas de dinheiro por conta, com saldo sempre
# consistente. Valores sao Money (gem money-rails), guardados em centavos.
#
#   caixa = Ledger::Account.create!(name: 'Caixa', owner: empresa)
#   caixa.inflow!(150, description: 'Venda #42', category: 'vendas', source: pedido)
#   caixa.outflow!(Money.from_amount(40), description: 'Frete', category: 'logistica')
#   caixa.balance                                   # => Money (R$ 110,00)
#   Ledger.transfer(from: caixa, to: banco, amount: 100)
#   lancamento.reverse!                             # estorno (nada e apagado)
module Ledger
  # Moeda das contas novas (padrao: Money.default_currency, do money-rails).
  mattr_accessor :default_currency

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

      amount = BigDecimal(value.to_s)
      cents = amount * currency.subunit_to_unit
      raise ArgumentError, "#{value} tem mais casas decimais que #{currency.iso_code} permite" unless cents.frac.zero?

      Money.new(cents.to_i, currency)
    end

    # Move dinheiro entre duas contas da mesma moeda: uma saida na origem e
    # uma entrada no destino, na mesma transacao e ligadas pelo transfer_id.
    # Devolve [saida, entrada].
    def transfer(from:, to:, amount:, **)
      Posting.transfer!(from:, to:, amount:, **)
    end

    private

    def checked_currency(money, currency)
      return money if money.currency == currency

      raise CurrencyMismatch, "valor em #{money.currency.iso_code}, esperado #{currency.iso_code}"
    end
  end
end
