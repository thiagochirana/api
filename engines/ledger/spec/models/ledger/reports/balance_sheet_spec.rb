# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger::Reports::BalanceSheet do
  subject(:balance_sheet) { described_class.new(owner: nil, at: Date.new(2026, 12, 31)) }

  let(:ativo) { create(:ledger_account, name: 'Ativo') }
  let(:caixa) { ativo.children.create!(name: 'Caixa') }
  let(:emprestimo) { create(:ledger_account, :liability, name: 'Emprestimo') }
  let(:capital) { create(:ledger_account, :equity, name: 'Capital') }
  let(:vendas) { create(:ledger_account, :revenue, name: 'Vendas') }
  let(:despesas) { create(:ledger_account, :expense, name: 'Despesas') }

  before do
    at = Time.zone.local(2026, 6, 1)
    caixa.inflow!(1000, from: capital, occurred_at: at)
    caixa.inflow!(500, from: emprestimo, occurred_at: at)
    caixa.inflow!(300, from: vendas, occurred_at: at)
    caixa.outflow!(100, to: despesas, occurred_at: at)
  end

  it 'ativo = passivo + PL + resultado' do
    expect(balance_sheet.to_h).to eq(assets: brl(1700), liabilities: brl(500), equity: brl(1000),
                                     result_of_period: brl(200))
    expect(balance_sheet).to be_balanced
  end

  it 'lista as contas do tipo em arvore com saldo consolidado' do
    expect(balance_sheet.accounts(:asset).map { [it.first.account.name, it.first.depth, it.last] })
      .to eq([['Ativo', 0, brl(1700)], ['Caixa', 1, brl(1700)]])
  end
end
