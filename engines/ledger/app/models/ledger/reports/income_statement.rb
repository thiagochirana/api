# frozen_string_literal: true

module Ledger
  module Reports
    # DRE (demonstracao do resultado) por competencia, em Money.
    #
    #   dre = Ledger::Reports::IncomeStatement.new(owner: loja, from: Date.new(2026, 1, 1), to: Date.new(2026, 1, 31))
    #   dre.rows       # [[:gross_revenue, Money], [:deductions, Money], [:net_revenue, Money], ...]
    #   dre.net_income
    #   dre.breakdown  # { operating_expenses: [[conta, Money], ...], ... }
    #
    # Sinal: o que aumenta o resultado e positivo (receitas), o que reduz e
    # negativo (deducoes, custos, despesas). Linha de cada conta: dre_line dela
    # ou da ancestral mais proxima; receitas/despesas sem linha vao em :unclassified.
    # Ficam de fora: transacoes pendentes/canceladas e o encerramento do exercicio.
    class IncomeStatement
      LINES = %i[gross_revenue deductions costs operating_expenses financial_result income_taxes unclassified].freeze
      SUBTOTALS = {
        net_revenue: %i[gross_revenue deductions],
        gross_profit: %i[net_revenue costs],
        operating_result: %i[gross_profit operating_expenses],
        result_before_taxes: %i[operating_result financial_result],
        net_income: %i[result_before_taxes income_taxes unclassified]
      }.freeze
      LAYOUT = %i[gross_revenue deductions net_revenue costs gross_profit operating_expenses operating_result
                  financial_result result_before_taxes income_taxes unclassified net_income].freeze

      attr_reader :from, :to, :currency

      # tags: { dimensao => valor } filtra transacoes que tenham todas essas tags.
      def initialize(owner:, from:, to:, currency: Ledger.currency, tags: {})
        @owner_type, @owner_id = Ledger.owner_ref(owner)
        @from = from.is_a?(Date) ? from.in_time_zone.beginning_of_day : from
        @to = to.is_a?(Date) ? to.in_time_zone.end_of_day : to
        @currency = currency.to_s.upcase
        @tags = tags
      end

      # Linhas e subtotais, na ordem do DRE.
      def rows
        LAYOUT.map { [it, values.fetch(it)] }
      end

      delegate :to_h, to: :rows

      (LINES + SUBTOTALS.keys).each do |line|
        define_method(line) { values.fetch(line) }
      end

      # Valor de cada conta movimentada, agrupado por linha.
      def breakdown
        per_account.each_with_object(Hash.new { |hash, key| hash[key] = [] }) do |(account, amount), result|
          result[line_of(account)] << [account, amount]
        end
      end

      private

      def values
        @values ||= begin
          totals = LINES.index_with { money(0) }
          per_account.each { |account, amount| totals[line_of(account)] += amount }
          SUBTOTALS.each { |name, parts| totals[name] = parts.sum(money(0)) { totals.fetch(it) } }
          totals
        end
      end

      # { conta => Money no sentido do resultado (credito +) }
      def per_account
        @per_account ||= begin
          raw = scope.group(:account_id).sum(:amount_cents)
          tree.accounts.select { raw.key?(it.id) }.index_with { -money(raw.fetch(it.id)) }
        end
      end

      def scope
        ids = tree.accounts.select { (it.revenue? || it.expense?) && it.currency == currency }.map(&:id)
        scope = Entry.joins(:ledger_transaction).where(account_id: ids, occurred_at: from..to)
                     .merge(Transaction.posted.regular)
        Tag.resolve_filter(scope, @owner_type, @owner_id, @tags)
      end

      def line_of(account)
        tree.dre_line(account)&.to_sym || :unclassified
      end

      def tree
        @tree ||= Tree.of(@owner_type, @owner_id)
      end

      # Soma do banco (centavos) -> Money.
      def money(cents)
        Money.new(cents, currency)
      end
    end
  end
end
