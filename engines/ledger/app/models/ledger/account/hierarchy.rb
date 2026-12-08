# frozen_string_literal: true

module Ledger
  # Arvore do plano de contas: mae, filhas, mover galho, linha do DRE herdada.
  module Account::Hierarchy
    extend ActiveSupport::Concern

    included do
      belongs_to :parent, class_name: 'Ledger::Account', optional: true, inverse_of: :children
      has_many :children, -> { order(:position, :name, :id) }, class_name: 'Ledger::Account',
                                                               foreign_key: :parent_id, inverse_of: :parent,
                                                               dependent: :restrict_with_exception

      scope :roots, -> { where(parent_id: nil) }

      before_validation :inherit_from_parent, on: :create
      before_validation :lock_tree, on: :update, if: :will_save_change_to_parent_id?
      validate :parent_compatible, if: :parent_record
      validate :no_cycle, if: -> { persisted? && will_save_change_to_parent_id? && parent_id }
    end

    class_methods do
      # Plano de contas do dono, em ordem de exibicao: [Ledger::Tree::Node(account, depth), ...]
      def tree(owner: nil)
        Ledger::Tree.for(owner).nodes
      end
    end

    # O galho desta conta (ela inclusive), com a profundidade relativa.
    def subtree
      owner_tree.nodes(self)
    end

    def subtree_ids
      owner_tree.subtree_ids(self)
    end

    def ancestors
      owner_tree.ancestors(self)
    end

    def root?
      parent_id.nil?
    end

    def leaf?
      !children.exists?
    end

    # Linha do DRE desta conta ou herdada da ancestral mais proxima.
    def effective_dre_line
      dre_line || ancestors.find(&:dre_line)&.dre_line
    end

    # Move o galho para outra mae (nil = raiz). Mesmo tipo, moeda e dono.
    def move_to(new_parent, position: self.position)
      update!(parent: new_parent, position:)
    end

    private

    def owner_tree
      Ledger::Tree.of(owner_type, owner_id)
    end

    # A mae sem carga preguicosa (strict_loading): a associacao se ja veio, senao uma consulta.
    def parent_record
      return if parent_id.nil? && !association(:parent).loaded?

      association(:parent).loaded? ? parent : (@parent_record ||= Ledger::Account.find_by(id: parent_id))
    end

    # Mover galho trava o livro do dono (exclusivo): dois movimentos simultaneos
    # nao criam ciclo. As validacoes rodam dentro da mesma transacao do save.
    def lock_tree
      Ledger::Book.lock_exclusive!(owner_type, owner_id)
    end

    def inherit_from_parent
      mother = parent_record
      return unless mother

      self.kind ||= mother.kind
      self.currency = mother.currency
      self.owner_type = mother.owner_type
      self.owner_id = mother.owner_id
    end

    def parent_compatible
      mother = parent_record
      errors.add(:parent, :invalid, message: 'precisa ter o mesmo tipo') if mother.kind != kind
      errors.add(:parent, :invalid, message: 'precisa ter a mesma moeda') if mother.currency != currency
      return if [mother.owner_type, mother.owner_id] == [owner_type, owner_id]

      errors.add(:parent, :invalid, message: 'precisa ser do mesmo dono')
    end

    def no_cycle
      return unless subtree_ids.include?(parent_id)

      errors.add(:parent, :invalid, message: 'nao pode estar dentro do proprio galho')
    end
  end
end
