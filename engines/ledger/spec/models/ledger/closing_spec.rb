# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger::Closing do
  let(:caixa) { create(:ledger_account, name: 'Caixa') }
  let(:vendas) { create(:ledger_account, :revenue, name: 'Vendas', dre_line: :gross_revenue) }
  let(:aluguel) { create(:ledger_account, :expense, name: 'Aluguel', dre_line: :operating_expenses) }
  let(:lucros) { create(:ledger_account, :equity, name: 'Lucros acumulados') }

  before do
    caixa.inflow!(1000, from: vendas, occurred_at: Time.zone.local(2026, 3, 10))
    caixa.outflow!(300, to: aluguel, occurred_at: Time.zone.local(2026, 3, 20))
  end

  describe '.close_period!' do
    it 'grava snapshots e o saldo continua o mesmo' do
      before_close = [caixa.balance, caixa.balance(at: Time.zone.local(2026, 3, 15))]
      Ledger.close_period!(owner: nil, through: Date.new(2026, 3, 31))

      expect(Ledger::BalanceSnapshot.find_by(account: caixa).balance).to eq(brl(700))
      book = Ledger::Book.find_by(owner_type: nil, owner_id: nil)
      expect(book.closed_until).to eq(Time.zone.local(2026, 4, 1))
      expect(Ledger::Period.where(book:).pluck(:closed_until)).to eq([book.closed_until])
      expect([caixa.balance, caixa.balance(at: Time.zone.local(2026, 3, 15))]).to eq(before_close)
    end

    it 'impede lancamentos no periodo fechado, mas aceita depois dele' do
      Ledger.close_period!(owner: nil, through: Date.new(2026, 3, 31))

      expect { caixa.inflow!(1, from: vendas, occurred_at: Time.zone.local(2026, 3, 31, 23)) }
        .to raise_error(Ledger::PeriodClosed)
      caixa.inflow!(1, from: vendas, occurred_at: Time.zone.local(2026, 4, 1))
      expect(caixa.balance).to eq(brl(701))
    end

    it 'nao reabre nem fecha com pendentes no periodo' do
      caixa.inflow!(5, from: vendas, occurred_at: Time.zone.local(2026, 3, 25), status: :pending)
      expect do
        Ledger.close_period!(owner: nil, through: Date.new(2026, 3, 31))
      end.to raise_error(Ledger::Error, /pendentes/)

      Ledger.close_period!(owner: nil, through: Date.new(2026, 3, 1))
      expect { Ledger.close_period!(owner: nil, through: Date.new(2026, 2, 1)) }.to raise_error(Ledger::PeriodClosed)
    end
  end

  describe '.close_fiscal_year!' do
    it 'leva o resultado para o patrimonio liquido sem mexer no DRE' do
      Ledger.close_fiscal_year!(owner: nil, year_end: Date.new(2026, 12, 31), retained_earnings: lucros)

      expect([vendas.balance, aluguel.balance, lucros.balance]).to eq([brl(0), brl(0), brl(700)])
      dre = Ledger::Reports::IncomeStatement.new(owner: nil, from: Date.new(2026, 1, 1), to: Date.new(2026, 12, 31))
      expect(dre.net_income).to eq(brl(700))
      expect(Ledger::Transaction.where(closing: true).count).to eq(1)
    end

    it 'exige uma conta de patrimonio liquido' do
      expect { Ledger.close_fiscal_year!(owner: nil, year_end: Date.new(2026, 12, 31), retained_earnings: caixa) }
        .to raise_error(ArgumentError)
    end
  end
end
