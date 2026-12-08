# frozen_string_literal: true

module Ledger
  # Plano de contas de um dono, montado em memoria com uma consulta so
  # (planos de contas tem dezenas a centenas de contas, nao milhoes).
  #
  #   tree = Ledger::Tree.for(loja)
  #   tree.nodes.each { |node| puts "#{'  ' * node.depth}#{node.account.name}" }
  class Tree
    Node = Data.define(:account, :depth)

    def self.for(owner)
      owner_type, owner_id = Ledger.owner_ref(owner)
      of(owner_type, owner_id)
    end

    def self.of(owner_type, owner_id)
      new(Account.where(owner_type:, owner_id:).order(:position, :name, :id).to_a)
    end

    attr_reader :accounts

    def initialize(accounts)
      @accounts = accounts
      @by_id = accounts.index_by(&:id)
      @children = accounts.group_by(&:parent_id)
    end

    # Contas em ordem de exibicao (mae antes das filhas), com a profundidade.
    # root: so o galho daquela conta.
    def nodes(root = nil)
      starts = root ? [find(root)] : @children.fetch(nil, [])
      starts.flat_map { walk(it, 0) }
    end

    def find(account_or_id)
      @by_id.fetch(account_or_id.is_a?(Account) ? account_or_id.id : account_or_id)
    end

    def children(account)
      @children.fetch(find(account).id, [])
    end

    # A conta e todas as descendentes.
    def subtree_ids(account)
      nodes(account).map { it.account.id }
    end

    # Da mae ate a raiz.
    def ancestors(account)
      chain = []
      current = find(account)
      chain << current while (current = @by_id[current.parent_id])
      chain
    end

    # Linha do DRE da conta ou da ancestral mais proxima que tenha uma.
    def dre_line(account)
      account = find(account)
      account.dre_line || ancestors(account).find(&:dre_line)&.dre_line
    end

    private

    def walk(account, depth)
      [Node.new(account, depth), *@children.fetch(account.id, []).flat_map { walk(it, depth + 1) }]
    end
  end
end
