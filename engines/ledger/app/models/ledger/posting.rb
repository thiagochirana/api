# frozen_string_literal: true

module Ledger
  # Grava lancamentos. Toda escrita trava as contas envolvidas
  # (SELECT ... FOR UPDATE), entao o saldo fica certo mesmo com varios
  # processos lancando na mesma conta ao mesmo tempo.
  module Posting
    module_function

    def post!(account, direction:, amount:, **)
      ApplicationRecord.transaction do
        lock!(account)
        write!(account, direction:, amount:, **)
      end
    end

    def transfer!(from:, to:, amount:, idempotency_key: nil, **attributes)
      raise ArgumentError, 'origem e destino sao a mesma conta' if from == to
      raise CurrencyMismatch, "#{from.currency} -> #{to.currency}" if from.currency != to.currency

      ApplicationRecord.transaction do
        lock!(from, to)
        existing = idempotency_key && from.entries.find_by(idempotency_key:)
        next [existing, existing.counterpart] if existing

        transfer_id = SecureRandom.uuid
        [write!(from, direction: :outflow, amount:, transfer_id:, idempotency_key:, **attributes),
         write!(to, direction: :inflow, amount:, transfer_id:, idempotency_key:, **attributes)]
      end
    end

    def reverse!(entry, description: nil, occurred_at: Time.current)
      entries = reversible_group(entry)
      transfer_id = SecureRandom.uuid if entry.transfer?

      ApplicationRecord.transaction do
        lock!(*entries.map(&:account))
        ensure_reversible!(entries)
        reversals = entries.map do |original|
          write!(original.account, **reversal_attributes(original, description:, occurred_at:, transfer_id:))
        end
        reversals.find { it.reversal_of_id == entry.id }
      end
    end

    # Trava em ordem de id: duas transferencias A->B e B->A nao travam uma a outra.
    def lock!(*accounts)
      accounts.uniq.sort_by(&:id).each(&:lock!)
    end

    # Chamar com a conta ja travada.
    def write!(account, direction:, amount:, idempotency_key: nil, **attributes)
      existing = idempotency_key && account.entries.find_by(idempotency_key:)
      return existing if existing

      money = Ledger.to_money(amount, account.currency)
      entry = account.entries.build(direction:, amount_cents: money.cents, currency: account.currency,
                                    idempotency_key:, **attributes)
      entry.balance_after_cents = account.balance_cents + entry.signed_cents
      check_funds!(account, entry)
      entry.save!
      account.update_column(:balance_cents, entry.balance_after_cents) # rubocop:disable Rails/SkipsModelValidations
      entry
    end

    def check_funds!(account, entry)
      return if entry.inflow? || account.allow_negative_balance? || !entry.balance_after_cents.negative?

      raise InsufficientFunds, "saldo #{account.balance.format}, saida de #{entry.amount.format}"
    end

    # Numa transferencia, as duas pontas sao estornadas juntas.
    def reversible_group(entry)
      entry.transfer? ? Entry.where(transfer_id: entry.transfer_id).order(:id).to_a : [entry]
    end

    def ensure_reversible!(entries)
      raise NotReversible, 'estorno nao pode ser estornado' if entries.any?(&:reversal?)
      raise NotReversible, 'lancamento ja estornado' if Entry.exists?(reversal_of_id: entries.map(&:id))
    end

    def reversal_attributes(original, description:, occurred_at:, transfer_id:)
      { direction: original.opposite_direction, amount: original.amount, reversal_of: original,
        transfer_id:, occurred_at:, category: original.category, source: original.source,
        description: description || "Estorno do lancamento ##{original.id}" }
    end
  end
end
