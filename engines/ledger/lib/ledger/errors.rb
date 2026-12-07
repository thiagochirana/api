# frozen_string_literal: true

module Ledger
  class Error < StandardError; end

  # Saida maior que o saldo em conta que nao aceita saldo negativo.
  class InsufficientFunds < Error; end

  # Valor em moeda diferente da conta (ou transferencia entre moedas).
  class CurrencyMismatch < Error; end

  # Lancamento que ja foi estornado, ou estorno de um estorno.
  class NotReversible < Error; end
end
