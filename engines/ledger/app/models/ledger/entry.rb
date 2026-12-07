# frozen_string_literal: true

module Ledger
  # Um lancamento: entrada (inflow) ou saida (outflow) de uma conta.
  #
  # Imutavel: depois de gravado nao muda nem e apagado. Para corrigir, estorne
  # (#reverse!), o que grava um lancamento no sentido oposto.
  #
  # amount e sempre positivo (Money); signed_amount e negativo nas saidas.
  # balance_after e o saldo da conta logo depois do lancamento, na ordem em
  # que foram gravados (para saldo por data do fato: Account#balance_at).
  class Entry < ApplicationRecord
    enum :direction, { inflow: 'inflow', outflow: 'outflow' }, validate: true

    belongs_to :account, inverse_of: :entries
    belongs_to :source, polymorphic: true, optional: true
    belongs_to :reversal_of, class_name: 'Ledger::Entry', optional: true, inverse_of: :reversal
    has_one :reversal, class_name: 'Ledger::Entry', foreign_key: :reversal_of_id, inverse_of: :reversal_of,
                       dependent: :restrict_with_exception

    monetize :amount_cents, with_model_currency: :currency
    monetize :balance_after_cents, with_model_currency: :currency

    # Descricao e metadados podem ter dados de clientes: cifrados em repouso.
    serialize :metadata, coder: JSON, type: Hash
    encrypts :description, :metadata

    attribute :occurred_at, default: -> { Time.current }

    validates :amount_cents, numericality: { only_integer: true, greater_than: 0 }
    validates :balance_after_cents, numericality: { only_integer: true }
    validates :occurred_at, presence: true
    validate :currency_matches_account
    validate :reversal_consistent, if: :reversal_of

    scope :occurred_between, lambda { |from, to|
      scope = all
      scope = scope.where(occurred_at: from..) if from
      scope = scope.where(occurred_at: ..to) if to
      scope
    }
    scope :in_category, ->(category) { where(category:) }

    # Imutavel depois de gravado (update e destroy levantam ActiveRecord::ReadOnlyRecord).
    def readonly?
      persisted? || super
    end

    def signed_amount
      outflow? ? -amount : amount
    end

    def signed_cents
      outflow? ? -amount_cents : amount_cents
    end

    def opposite_direction
      inflow? ? 'outflow' : 'inflow'
    end

    def reversal?
      reversal_of_id.present?
    end

    def reversed?
      Entry.exists?(reversal_of_id: id)
    end

    def transfer?
      transfer_id.present?
    end

    # A outra ponta de uma transferencia.
    def counterpart
      Entry.where(transfer_id:).where.not(id:).first if transfer?
    end

    # Estorna o lancamento (numa transferencia, as duas pontas). Devolve o estorno.
    def reverse!(description: nil, occurred_at: Time.current)
      Posting.reverse!(self, description:, occurred_at:)
    end

    private

    def currency_matches_account
      errors.add(:currency, :inclusion) if account && currency != account.currency
    end

    def reversal_consistent
      errors.add(:reversal_of, :invalid) if reversal_of.account_id != account_id ||
                                            reversal_of.direction == direction ||
                                            reversal_of.amount_cents != amount_cents
    end
  end
end
