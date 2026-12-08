# frozen_string_literal: true

module Ledger
  # Monta e grava uma transacao em partidas dobradas. Use via Ledger.post!:
  #
  #   Ledger.post!(description: 'Venda #42', source: pagamento, idempotency_key: "pagamento-#{pagamento.id}",
  #                status: :posted, created_by: usuario, tags: { loja: 'Centro' }, metadata: {}) do |t|
  #     t.debit  gateway_a_receber, 99.01
  #     t.debit  taxas,              0.99
  #     t.credit vendas,           100.00
  #   end
  #
  # Tudo ou nada: se nao fechar em zero, se uma conta protegida ficaria
  # negativa ou se o periodo estiver fechado, nada e gravado.
  class Posting
    Line = Data.define(:account, :amount) # amount: Money com sinal (+ debito, - credito)

    attr_reader :lines

    def initialize(occurred_at: Time.current, status: :posted, tags: {}, attachments: [], **attributes)
      @attributes = attributes.merge(occurred_at:, status:)
      @tags = tags
      @attachments = Array(attachments)
      @lines = []
    end

    def debit(account, amount)
      add(account, amount, 1)
    end

    def credit(account, amount)
      add(account, amount, -1)
    end

    # Partida com sinal ja aplicado (+ debito, - credito), em Money ou numero
    # na moeda da conta.
    def entry(account, amount)
      @lines << Line.new(account, Ledger.to_money(amount, account.currency))
      self
    end

    def post!
      validate!
      ApplicationRecord.transaction(requires_new: true) { write! }
    rescue ActiveRecord::RecordNotUnique
      existing || raise
    end

    private

    def add(account, amount, sign)
      money = Ledger.to_money(amount, account.currency)
      raise ArgumentError, "valor precisa ser positivo (#{money.format})" unless money.positive?

      entry(account, money * sign)
    end

    def write!
      book = Book.lock_shared!(*owner)
      found = existing
      return found if found

      ensure_open_period!(book)
      guarded = lock_guarded_accounts
      transaction = create_transaction!
      guarded.each { ensure_funds!(it) }
      transaction
    end

    def validate!
      raise Unbalanced, 'a transacao precisa de ao menos duas partidas' if lines.size < 2
      raise Error, 'todas as contas precisam ser do mesmo dono' if accounts.map(&:owner_ref).uniq.size > 1

      ensure_balanced!
      ensure_active_accounts!
    end

    def ensure_balanced!
      lines.group_by { it.account.currency }.each do |currency, group|
        difference = group.sum(Money.new(0, currency), &:amount)
        raise Unbalanced, "debitos e creditos em #{currency} diferem em #{difference.format}" unless difference.zero?
      end
    end

    # Estornos e encerramentos podem movimentar contas arquivadas (zerar o que ficou nelas).
    def ensure_active_accounts!
      return if @attributes[:reversal_of] || @attributes[:closing]

      archived = accounts.find(&:archived?)
      raise ArchivedAccount, "conta arquivada: #{archived.name}" if archived
    end

    def accounts
      lines.map(&:account).uniq
    end

    def owner
      accounts.first.owner_ref
    end

    def existing
      key = @attributes[:idempotency_key]
      key && Transaction.find_by(owner_type: owner[0], owner_id: owner[1], idempotency_key: key)
    end

    def ensure_open_period!(book)
      raise PeriodClosed, "periodo fechado ate #{book.closed_until}" if book.closed?(@attributes[:occurred_at])
    end

    # Contas que nao podem ficar negativas: trava em ordem de id (sem deadlock).
    def lock_guarded_accounts
      guarded = accounts.reject(&:allow_negative_balance?).sort_by(&:id)
      Account.where(id: guarded.map(&:id)).order(:id).lock.load if guarded.any?
      guarded
    end

    def create_transaction!
      transaction = Transaction.new(owner_type: owner[0], owner_id: owner[1], **@attributes)
      lines.each { build_entry(transaction, it) }
      transaction.tags = Tag.resolve(*owner, @tags)
      transaction.attachments.attach(@attachments) if @attachments.any?
      transaction.save!
      transaction
    end

    def build_entry(transaction, line)
      transaction.entries.build(account: line.account, amount: line.amount, occurred_at: transaction.occurred_at)
    end

    def ensure_funds!(account)
      available = account.available_balance
      return unless available.negative?

      raise InsufficientFunds, "#{account.name} ficaria com #{available.format}"
    end
  end
end
