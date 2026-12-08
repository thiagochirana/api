# frozen_string_literal: true

module Ledger
  # O livro de um dono (empresa, loja... ou nil para o livro global). Guarda ate
  # quando o periodo esta fechado e serve de trava para coordenar operacoes:
  #
  # - lancamentos travam a linha em modo compartilhado (rodam em paralelo entre si);
  # - fechamento e mudanca na arvore de contas travam em modo exclusivo
  #   (esperam os lancamentos em andamento e bloqueiam novos ate terminar).
  #
  # As travas sao do proprio ActiveRecord (SELECT ... FOR SHARE / FOR UPDATE) e
  # valem ate o fim da transacao do banco.
  class Book < ApplicationRecord
    belongs_to :owner, polymorphic: true, optional: true
    has_many :periods, -> { order(:closed_until) }, inverse_of: :book, dependent: :restrict_with_exception

    # Livro do dono, criado na primeira vez (seguro com concorrencia).
    def self.for(owner_type, owner_id)
      create_or_find_by!(owner_type:, owner_id:)
    end

    def self.lock_shared!(owner_type, owner_id)
      self.for(owner_type, owner_id).lock!('FOR SHARE')
    end

    def self.lock_exclusive!(owner_type, owner_id)
      self.for(owner_type, owner_id).lock!
    end

    def self.closed_until(owner_type, owner_id)
      find_by(owner_type:, owner_id:)&.closed_until
    end

    def closed?(time)
      closed_until.present? && time < closed_until
    end
  end
end
