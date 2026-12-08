# frozen_string_literal: true

module Ledger
  # Saldos em Money, no sentido natural do tipo da conta.
  module Account::Balances
    Statement = Data.define(:opening, :lines, :closing)
    StatementLine = Data.define(:entry, :balance)

    # Consolidado: a conta e todo o galho abaixo dela. at: saldo ate aquele momento.
    def balance(at: nil)
      natural(Balance.of(subtree_ids, currency:, at:))
    end

    # So o que foi lancado nesta conta (sem as filhas).
    def own_balance(at: nil)
      natural(Balance.of(id, currency:, at:))
    end

    # Saldo efetivado menos o que esta reservado em transacoes pendentes.
    def available_balance
      natural(Balance.of(id, currency:, pending: true, sign:))
    end

    # Extrato desta conta (sem as filhas), com saldo apos cada partida efetivada.
    def statement(from: nil, to: nil)
      running = from ? Balance.of(id, currency:, before: from) : money(0)
      opening = natural(running)
      lines = statement_entries(from, to).map do |entry|
        running += entry.amount
        StatementLine.new(entry, natural(running))
      end
      Statement.new(opening, lines, natural(running))
    end

    def money(cents)
      Money.new(cents, currency)
    end

    private

    # Bruto (debito +, credito -) -> sentido natural do tipo da conta.
    def natural(raw)
      raw * sign
    end

    def statement_entries(from, to)
      scope = entries.joins(:ledger_transaction).merge(Transaction.posted).includes(:ledger_transaction)
      scope = scope.where(occurred_at: from..) if from
      scope = scope.where(occurred_at: ..to) if to
      scope.order(:occurred_at, :id)
    end
  end
end
