# frozen_string_literal: true

module Ledger
  # Saldo bruto (debito +, credito -) de um conjunto de contas do mesmo dono:
  # snapshot do ultimo fechamento + partidas efetivadas depois dele.
  #
  # Cada fechamento grava snapshot de todas as contas ja movimentadas, entao o
  # ultimo fechamento (as_of) vale para todas: conta sem snapshot nessa data nao
  # tinha partidas antes dela. E nada entra num periodo fechado, entao o
  # snapshot nunca fica velho.
  module Balance
    module_function

    # Money na moeda informada (as contas sao todas dessa moeda).
    # at: partidas com occurred_at <= at (nil = todas); before: occurred_at < before.
    # pending: soma tambem as pendentes que REDUZEM o saldo natural (sign) - saldo disponivel.
    def of(ids, currency:, at: nil, before: nil, pending: false, sign: 1)
      Money.new(cents(Array(ids), at:, before:, pending:, sign:), currency)
    end

    # Os totais vem do banco em centavos (SUM); viram Money em .of.
    def cents(ids, at:, before:, pending:, sign:)
      return 0 if ids.empty?

      snapshots = BalanceSnapshot.where(account_id: ids)
      snapshots = snapshots.where(as_of: ..(before || at)) if before || at
      as_of = snapshots.maximum(:as_of)

      opening = as_of ? snapshots.where(as_of:).sum(:balance_cents) : 0
      opening + entries(ids, as_of:, at:, before:, pending:, sign:).sum(:amount_cents)
    end

    def entries(ids, as_of:, at:, before:, pending:, sign:)
      scope = Entry.joins(:ledger_transaction).where(account_id: ids)
      scope = scope.where(occurred_at: as_of..) if as_of
      if before
        scope = scope.where(occurred_at: ...before)
      elsif at
        scope = scope.where(occurred_at: ..at)
      end

      posted = scope.where(ledger_transactions: { status: 'posted' })
      return posted unless pending

      reducing = sign.positive? ? (..-1) : (1..)
      posted.or(scope.where(ledger_transactions: { status: 'pending' }, amount_cents: reducing))
    end
  end
end
