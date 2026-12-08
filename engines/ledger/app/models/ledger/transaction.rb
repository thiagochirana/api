# frozen_string_literal: true

module Ledger
  # Um fato contabil: 2+ partidas (Ledger::Entry) que somam zero por moeda.
  # Crie com Ledger.post! (ou os atalhos inflow!/outflow!/Ledger.transfer).
  #
  # Imutavel: so o status muda (pending -> posted ou voided) e nao pode ser
  # apagada. Para corrigir, estorne (#reverse!).
  class Transaction < ApplicationRecord
    enum :status, { pending: 'pending', posted: 'posted', voided: 'voided' }, default: :posted, validate: true

    belongs_to :owner, polymorphic: true, optional: true
    belongs_to :source, polymorphic: true, optional: true
    belongs_to :created_by, polymorphic: true, optional: true
    belongs_to :reversal_of, class_name: 'Ledger::Transaction', optional: true, inverse_of: :reversal
    has_one :reversal, class_name: 'Ledger::Transaction', foreign_key: :reversal_of_id, inverse_of: :reversal_of,
                       dependent: :restrict_with_exception
    has_many :entries, -> { order(:id) }, foreign_key: :transaction_id, inverse_of: :ledger_transaction,
                                          dependent: :restrict_with_exception
    has_many :transaction_tags, inverse_of: :ledger_transaction,
                                dependent: :restrict_with_exception
    has_many :tags, through: :transaction_tags
    has_many_attached :attachments # comprovantes (nota, recibo...)

    # Descricao e metadados podem ter dados de clientes: cifrados em repouso.
    serialize :metadata, coder: JSON, type: Hash
    encrypts :description, :metadata

    attr_readonly :owner_type, :owner_id, :occurred_at, :description, :metadata, :source_type, :source_id,
                  :created_by_type, :created_by_id, :reversal_of_id, :idempotency_key, :closing

    attribute :occurred_at, default: -> { Time.current }

    validates :occurred_at, presence: true
    validate :balanced_entries, on: :create
    validate :status_transition, on: :update

    before_create { self.posted_at ||= Time.current if posted? }
    before_destroy(prepend: true) { raise ActiveRecord::ReadOnlyRecord, 'transacao contabil nao e apagada (estorne)' }

    scope :regular, -> { where(closing: false) }

    def reversal?
      reversal_of_id.present?
    end

    def reversed?
      Transaction.exists?(reversal_of_id: id)
    end

    # Soma dos debitos, em Money (transacao de uma moeda so).
    def total
      debits = Entry.where(transaction_id: id).to_a.select(&:debit?)
      debits.sum(Money.new(0, debits.first&.currency || Ledger.currency), &:amount)
    end

    # Pendente -> efetivada.
    def post!
      transition!(:posted, posted_at: Time.current)
    end

    # Pendente -> cancelada (libera o saldo reservado).
    def void!
      transition!(:voided, voided_at: Time.current)
    end

    # Grava a transacao oposta (mesmas contas, sinais invertidos). Devolve o estorno.
    def reverse!(description: nil, occurred_at: Time.current, created_by: nil)
      ensure_reversible!
      originals = Entry.where(transaction_id: id).includes(:account).order(:id)
      Ledger.post!(description: description || "Estorno da transacao ##{id}", occurred_at:, created_by:,
                   source_type:, source_id:, reversal_of: self, idempotency_key: "ledger-reversal-#{id}") do |posting|
        originals.each { posting.entry(it.account, -it.amount) }
      end
    end

    private

    # Toda transacao tem 2+ partidas, nas contas do mesmo dono e na moeda de
    # cada conta, somando zero em cada moeda.
    def balanced_entries
      lines = entries.to_a
      return errors.add(:entries, :too_short, count: 2) if lines.size < 2

      lines.each { it.occurred_at = occurred_at }
      accounts = Account.where(id: lines.map(&:account_id)).index_by(&:id)
      lines.each { check_account(it, accounts[it.account_id]) }
      check_sum_zero(lines)
    end

    def check_account(line, account)
      message =
        if account.nil? then 'sem conta'
        elsif account.owner_ref != owner_ref then 'em conta de outro dono'
        elsif line.currency != account.currency
          "em #{line.currency} na conta #{account.name} (#{account.currency})"
        end
      errors.add(:entries, :invalid, message:) if message
    end

    def check_sum_zero(lines)
      lines.group_by(&:currency).each do |currency, group|
        next if group.sum(Money.new(0, currency), &:amount).zero?

        errors.add(:entries, :invalid, message: "em #{currency} nao fecham em zero")
      end
    end

    def status_transition
      return unless will_save_change_to_status?
      return if status_in_database == 'pending'

      errors.add(:status, :invalid, message: "transacao #{status_in_database} nao muda mais de status")
    end

    def owner_ref
      [owner_type, owner_id]
    end

    def ensure_reversible!
      raise NotReversible, 'so transacoes efetivadas podem ser estornadas' unless posted?
      raise NotReversible, 'um estorno nao pode ser estornado' if reversal?
      raise NotReversible, 'transacao ja estornada' if reversed?
    end

    def transition!(status, **timestamps)
      with_lock do
        raise InvalidTransition, "transacao #{self.status} nao pode virar #{status}" unless pending?

        update!(status:, **timestamps)
      end
      self
    end
  end
end
