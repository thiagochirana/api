# frozen_string_literal: true

module Ledger
  # Dimensao que cruza o plano de contas (centro de custo, loja, projeto...):
  #   Ledger.post!(tags: { centro_de_custo: 'Loja Centro' }) { ... }
  class Tag < ApplicationRecord
    belongs_to :owner, polymorphic: true, optional: true
    has_many :transaction_tags, dependent: :restrict_with_exception

    validates :dimension, :value, presence: true

    # { dimensao => valor } -> tags do dono (cria as que faltam).
    def self.resolve(owner_type, owner_id, pairs)
      pairs.map do |dimension, value|
        create_or_find_by!(owner_type:, owner_id:, dimension: dimension.to_s, value: value.to_s)
      end
    end

    # Restringe um escopo de partidas as transacoes que tem TODAS as tags.
    def self.resolve_filter(entries, owner_type, owner_id, pairs)
      pairs.reduce(entries) do |scope, (dimension, value)|
        tag = find_by(owner_type:, owner_id:, dimension: dimension.to_s, value: value.to_s)
        return entries.none unless tag

        scope.where(transaction_id: TransactionTag.where(tag_id: tag.id).select(:transaction_id))
      end
    end
  end
end
