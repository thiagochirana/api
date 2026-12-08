# frozen_string_literal: true

module Ledger
  class Error < StandardError; end

  # Debitos e creditos nao fecham, ou a transacao tem menos de duas partidas.
  class Unbalanced < Error; end

  # A transacao deixaria negativa uma conta com allow_negative_balance: false.
  class InsufficientFunds < Error; end

  # Valor em moeda diferente da conta.
  class CurrencyMismatch < Error; end

  # Lancamento em conta arquivada.
  class ArchivedAccount < Error; end

  # Lancamento (ou fechamento) dentro de um periodo ja fechado.
  class PeriodClosed < Error; end

  # Estorno de transacao nao efetivada, ja estornada, ou de um estorno.
  class NotReversible < Error; end

  # Mudanca de status invalida (so pending -> posted/voided).
  class InvalidTransition < Error; end
end
