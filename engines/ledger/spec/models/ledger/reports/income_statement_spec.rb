# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger::Reports::IncomeStatement do
  subject(:dre) { described_class.new(owner: nil, from: Date.new(2026, 1, 1), to: Date.new(2026, 1, 31)) }

  let(:caixa) { create(:ledger_account, name: 'Caixa') }
  let(:receitas) { create(:ledger_account, :revenue, name: 'Receitas', dre_line: :gross_revenue) }
  let(:vendas) { receitas.children.create!(name: 'Vendas') }
  let(:impostos) { create(:ledger_account, :expense, name: 'Simples', dre_line: :deductions) }
  let(:despesas) { create(:ledger_account, :expense, name: 'Despesas', dre_line: :operating_expenses) }
  let(:taxas) { despesas.children.create!(name: 'Taxas') }
  let(:outros) { create(:ledger_account, :expense, name: 'Sem linha') }
  let(:janeiro) { Time.zone.local(2026, 1, 15) }

  before do
    caixa.inflow!(1000, from: vendas, occurred_at: janeiro, tags: { loja: 'Centro' })
    caixa.outflow!(60, to: impostos, occurred_at: janeiro)
    caixa.outflow!(40, to: taxas, occurred_at: janeiro, tags: { loja: 'Centro' })
    caixa.outflow!(10, to: outros, occurred_at: janeiro)
    caixa.inflow!(500, from: vendas, occurred_at: Time.zone.local(2026, 2, 1)) # fora do periodo
    caixa.inflow!(99, from: vendas, occurred_at: janeiro, status: :pending) # pendente nao entra
  end

  it 'agrupa pela linha herdada e calcula os subtotais' do
    expect(dre.to_h).to include(gross_revenue: brl(1000), deductions: brl(-60), net_revenue: brl(940),
                                operating_expenses: brl(-40), operating_result: brl(900),
                                unclassified: brl(-10), net_income: brl(890))
    expect(dre.rows.first).to eq([:gross_revenue, brl(1000)])
  end

  it 'detalha por conta' do
    expect(dre.breakdown[:operating_expenses]).to eq([[taxas, brl(-40)]])
  end

  it 'estornos se anulam' do
    venda = Ledger::Transaction.joins(:entries).find_by(ledger_entries: { account_id: vendas.id })
    venda.reverse!(occurred_at: janeiro)
    expect(dre.gross_revenue).to eq(brl(0))
  end

  it 'filtra por tags' do
    centro = described_class.new(owner: nil, from: Date.new(2026, 1, 1), to: Date.new(2026, 1, 31),
                                 tags: { loja: 'Centro' })
    expect(centro.net_income).to eq(brl(960))
    expect(described_class.new(owner: nil, from: janeiro, to: janeiro,
                               tags: { loja: 'Norte' }).net_income).to eq(brl(0))
  end
end
