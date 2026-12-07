# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger::Account do
  subject(:account) { create(:ledger_account) }

  describe 'validacoes' do
    it 'comeca com saldo zero em BRL' do
      expect(account.balance).to eq(Money.new(0, 'BRL'))
    end

    it 'exige nome unico por dono (inclusive sem dono)' do
      duplicate = build(:ledger_account, name: account.name)
      expect(duplicate).not_to be_valid
      expect(duplicate.errors).to be_added(:name, :taken, value: account.name)
    end

    it 'recusa moeda desconhecida' do
      expect(build(:ledger_account, currency: 'XYZ')).not_to be_valid
    end

    it 'nao nasce com saldo (saldo inicial e uma entrada)' do
      expect(build(:ledger_account, balance_cents: 100)).not_to be_valid
    end

    it 'nao permite trocar a moeda' do
      expect { account.update!(currency: 'USD') }.to raise_error(ActiveRecord::ReadonlyAttributeError)
    end
  end

  describe '#inflow! / #outflow!' do
    it 'grava o lancamento e atualiza o saldo' do
      entry = account.inflow!(150, description: 'Venda #42', category: 'vendas')
      account.outflow!('40.10')

      expect(entry.amount).to eq(Money.from_amount(150, 'BRL'))
      expect(entry.balance_after).to eq(Money.from_amount(150, 'BRL'))
      expect(account.balance).to eq(Money.new(10_990, 'BRL'))
      expect(account.entries.last.signed_amount).to eq(Money.new(-4010, 'BRL'))
    end

    it 'aceita Money' do
      account.inflow!(Money.from_amount(10, 'BRL'))
      expect(account.balance_cents).to eq(1000)
    end

    it 'recusa Money em outra moeda' do
      expect { account.inflow!(Money.from_amount(10, 'USD')) }.to raise_error(Ledger::CurrencyMismatch)
    end

    it 'recusa valor zero ou negativo' do
      expect { account.inflow!(0) }.to raise_error(ActiveRecord::RecordInvalid)
      expect { account.inflow!(-5) }.to raise_error(ActiveRecord::RecordInvalid)
      expect(account.reload.balance_cents).to eq(0)
    end

    it 'nao deixa o saldo ficar negativo' do
      account.inflow!(10)
      expect { account.outflow!(10.01) }.to raise_error(Ledger::InsufficientFunds)
      expect(account.reload.balance_cents).to eq(1000)
      expect(account.entries.count).to eq(1)
    end

    it 'permite saldo negativo quando a conta aceita' do
      overdraft = create(:ledger_account, :overdraft)
      overdraft.outflow!(25)
      expect(overdraft.balance).to eq(Money.from_amount(-25, 'BRL'))
    end

    it 'e idempotente pela idempotency_key' do
      first = account.inflow!(50, idempotency_key: 'pagamento-1')
      again = account.inflow!(50, idempotency_key: 'pagamento-1')

      expect(again).to eq(first)
      expect(account.balance_cents).to eq(5000)
    end

    it 'liga o lancamento a sua origem' do
      source = create(:ledger_account)
      entry = account.inflow!(5, source:)
      expect(entry.reload.source).to eq(source)
    end
  end

  describe 'relatorios' do
    before do
      travel_to Time.zone.local(2026, 1, 10)
      account.inflow!(100, category: 'vendas')
      account.outflow!(30, category: 'frete', occurred_at: 5.days.ago)
      account.inflow!(20, category: 'vendas', occurred_at: 1.day.from_now)
    end

    it '#summary totaliza entradas, saidas e liquido no periodo' do
      expect(account.summary).to eq(inflow: Money.from_amount(120, 'BRL'), outflow: Money.from_amount(30, 'BRL'),
                                    net: Money.from_amount(90, 'BRL'))
      expect(account.summary(from: 1.day.ago)[:net]).to eq(Money.from_amount(120, 'BRL'))
    end

    it '#balance_at considera a data do fato' do
      expect(account.balance_at(1.day.ago)).to eq(Money.from_amount(-30, 'BRL'))
      expect(account.balance_at(Time.current)).to eq(Money.from_amount(70, 'BRL'))
    end

    it '#statement ordena pela data do fato' do
      expect(account.statement.map(&:category)).to eq(%w[frete vendas vendas])
      expect(account.statement(to: Time.current).count).to eq(2)
    end

    it 'filtra por categoria' do
      expect(account.entries.in_category('vendas').sum(:amount_cents)).to eq(12_000)
    end
  end

  it 'nao pode ser apagada com lancamentos' do
    account.inflow!(1)
    expect { account.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
  end
end
