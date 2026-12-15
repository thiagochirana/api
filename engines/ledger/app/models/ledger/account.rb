# frozen_string_literal: true

module Ledger
  # Uma conta do plano de contas. Forma uma arvore de qualquer profundidade:
  #
  #   despesas = Ledger::Account.create!(name: 'Despesas', kind: :expense, dre_line: :operating_expenses)
  #   pessoal  = despesas.children.create!(name: 'Pessoal')   # herda tipo, moeda, dono e linha do DRE
  #   pessoal.children.create!(name: 'Salarios')
  #
  # Tipos: asset (ativo), liability (passivo), equity (patrimonio liquido),
  # revenue (receita), expense (despesa). Saldos sao Money no sentido natural
  # do tipo (receita positiva quando ha vendas, despesa positiva quando ha gastos).
  class Account < ApplicationRecord
    include Ledger::Account::Hierarchy
    include Ledger::Account::Balances

    DEBIT_NORMAL = %w[asset expense].freeze

    enum :kind, { asset: 'asset', liability: 'liability', equity: 'equity', revenue: 'revenue',
                  expense: 'expense' }, validate: true
    enum :dre_line, { gross_revenue: 'gross_revenue', deductions: 'deductions', costs: 'costs',
                      operating_expenses: 'operating_expenses', financial_result: 'financial_result',
                      income_taxes: 'income_taxes' }, prefix: :dre, validate: { allow_nil: true }

    belongs_to :owner, polymorphic: true, optional: true
    has_many :entries, dependent: :restrict_with_exception, inverse_of: :account

    attribute :currency, default: -> { Ledger.currency }
    normalizes :currency, with: ->(value) { value.to_s.strip.upcase }
    normalizes :code, with: ->(value) { value.to_s.strip.presence }

    validates :name, presence: true, uniqueness: { scope: %i[owner_type owner_id parent_id] }
    validates :code, uniqueness: { scope: %i[owner_type owner_id] }, allow_nil: true
    validates :owner_type, :owner_id, presence: true, unless: -> { Ledger.allow_global_book }
    validate :currency_known
    validate :structure_frozen, on: :update

    scope :active, -> { where(archived_at: nil) }

    def debit_normal?
      DEBIT_NORMAL.include?(kind)
    end

    # +1 para contas de saldo devedor (ativo, despesa), -1 para as credoras.
    def sign
      debit_normal? ? 1 : -1
    end

    def owner_ref
      [owner_type, owner_id]
    end

    def archived?
      archived_at.present?
    end

    # Fora de uso: some das opcoes para lancamentos novos, mas o historico fica.
    def archive!
      update!(archived_at: Time.current)
    end

    def unarchive!
      update!(archived_at: nil)
    end

    # Atalhos de duas partidas (o dinheiro sai de `from` e entra nesta conta, ou o contrario).
    #   caixa.inflow!(150, from: vendas, description: 'Venda #42')
    #   caixa.outflow!(40, to: frete)
    def inflow!(amount, from:, **)
      Ledger.transfer(from:, to: self, amount:, **)
    end

    def outflow!(amount, to:, **)
      Ledger.transfer(from: self, to:, amount:, **)
    end

    private

    def currency_known
      errors.add(:currency, :inclusion) unless Money::Currency.find(currency)
    end

    # Tipo, moeda e dono definem o sinal e a moeda das partidas: nao mudam
    # depois que a conta tem filhas ou lancamentos.
    def structure_frozen
      return unless will_save_change_to_kind? || will_save_change_to_currency? ||
                    will_save_change_to_owner_id? || will_save_change_to_owner_type?
      return unless entries.exists? || children.exists?

      errors.add(:base, :structure_frozen, message: 'tem filhas ou lancamentos: tipo, moeda e dono nao mudam')
    end
  end
end
