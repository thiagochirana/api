# frozen_string_literal: true

module Ledger
  # Fechamento de periodo e encerramento do exercicio.
  module Closing
    module_function

    # Fecha tudo ate `through` (Date, inclusive, no fuso do app): grava o saldo de
    # cada conta movimentada (snapshot) e impede lancamentos nesse intervalo.
    def close_period!(owner:, through:, closed_by: nil)
      owner_type, owner_id = Ledger.owner_ref(owner)
      closed_until = through.to_date.next_day.in_time_zone

      ApplicationRecord.transaction(requires_new: true) do
        book = Book.lock_exclusive!(owner_type, owner_id)
        ensure_closable!(book, closed_until)
        snapshot!(owner_type, owner_id, closed_until)
        book.periods.create!(closed_until:, closed_at: Time.current, closed_by:)
        book.update!(closed_until:)
      end
    end

    # Zera as contas de receita e despesa (na moeda de `retained_earnings`)
    # contra o patrimonio liquido e fecha o periodo ate `year_end`. A transacao
    # de encerramento fica fora do DRE (closing: true).
    def close_fiscal_year!(owner:, year_end:, retained_earnings:, closed_by: nil)
      unless retained_earnings.equity?
        raise ArgumentError,
              'retained_earnings precisa ser uma conta de patrimonio liquido'
      end

      ApplicationRecord.transaction(requires_new: true) do
        Book.lock_exclusive!(*Ledger.owner_ref(owner))
        post_closing!(owner, year_end.to_date.in_time_zone.end_of_day, retained_earnings, closed_by)
        close_period!(owner:, through: year_end, closed_by:)
      end
    end

    def ensure_closable!(book, closed_until)
      last = book.closed_until
      raise PeriodClosed, "periodo ja fechado ate #{last}" if last && closed_until <= last

      pending = Transaction.pending.where(owner_type: book.owner_type, owner_id: book.owner_id)
                           .where(occurred_at: ...closed_until)
      raise Error, 'ha transacoes pendentes no periodo: efetive ou cancele antes de fechar' if pending.exists?
    end

    # Calculados sob a trava exclusiva do livro: nada entra no periodo enquanto isso.
    def snapshot!(owner_type, owner_id, closed_until)
      moved_accounts(owner_type, owner_id, closed_until).each do |account|
        balance = Balance.of(account.id, currency: account.currency, before: closed_until)
        BalanceSnapshot.create!(account:, as_of: closed_until, balance:)
      end
    end

    def moved_accounts(owner_type, owner_id, closed_until)
      moved = Entry.where(occurred_at: ...closed_until).select(:account_id)
      Account.where(owner_type:, owner_id:, id: moved)
    end

    def post_closing!(owner, occurred_at, retained_earnings, closed_by)
      posting = Posting.new(description: "Encerramento do exercicio #{occurred_at.to_date}", occurred_at:,
                            closing: true, created_by: closed_by)
      balances = result_balances(owner, retained_earnings.currency, occurred_at)
      return if balances.empty?

      balances.each { |account, raw| posting.entry(account, -raw) }
      total = balances.values.sum(Money.new(0, retained_earnings.currency))
      posting.entry(retained_earnings, total) unless total.zero?
      posting.post!
    end

    # { conta de receita/despesa => saldo bruto (Money) }, so as que tem saldo.
    def result_balances(owner, currency, at)
      result_accounts(owner, currency).index_with { Balance.of(it.id, currency:, at:) }.reject { _2.zero? }
    end

    def result_accounts(owner, currency)
      owner_type, owner_id = Ledger.owner_ref(owner)
      Account.where(owner_type:, owner_id:, kind: %w[revenue expense], currency:)
    end
  end
end
