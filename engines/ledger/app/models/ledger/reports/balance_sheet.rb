# frozen_string_literal: true

module Ledger
  module Reports
    # Balanco patrimonial em uma data, em Money:
    #
    #   balanco = Ledger::Reports::BalanceSheet.new(owner: loja, at: Date.new(2026, 12, 31))
    #   balanco.assets / balanco.liabilities / balanco.equity
    #   balanco.result_of_period   # receitas - despesas ainda nao encerradas no exercicio
    #   balanco.balanced?          # ativo = passivo + PL + resultado (sempre, em partidas dobradas)
    #   balanco.accounts(:asset)   # [[Tree::Node, Money consolidado], ...]
    class BalanceSheet
      attr_reader :at, :currency

      def initialize(owner:, at: nil, currency: Ledger.currency)
        @owner_type, @owner_id = Ledger.owner_ref(owner)
        @at = at.is_a?(Date) ? at.in_time_zone.end_of_day : at
        @currency = currency.to_s.upcase
      end

      def assets = natural(%w[asset])
      def liabilities = natural(%w[liability])
      def equity = natural(%w[equity])
      def result_of_period = natural(%w[revenue expense], sign: -1)

      def balanced?
        assets == liabilities + equity + result_of_period
      end

      def to_h
        { assets:, liabilities:, equity:, result_of_period: }
      end

      # Contas do tipo em arvore, com o saldo consolidado de cada uma.
      def accounts(kind)
        tree.nodes.select { it.account.kind == kind.to_s && it.account.currency == currency }
            .map { [it, it.account.balance(at:)] }
      end

      private

      def natural(kinds, sign: nil)
        accounts = tree.accounts.select { kinds.include?(it.kind) && it.currency == currency }
        sign ||= accounts.first&.sign || 1
        Balance.of(accounts.map(&:id), currency:, at:) * sign
      end

      def tree
        @tree ||= Tree.of(@owner_type, @owner_id)
      end
    end
  end
end
