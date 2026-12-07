# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger do
  describe '.to_money' do
    it 'converte numeros e strings sem arredondar' do
      expect(described_class.to_money(99.9)).to eq(Money.new(9990, 'BRL'))
      expect(described_class.to_money('10.50')).to eq(Money.new(1050, 'BRL'))
      expect(described_class.to_money(3, 'USD')).to eq(Money.new(300, 'USD'))
    end

    it 'recusa mais casas decimais que a moeda permite' do
      expect { described_class.to_money(10.005) }.to raise_error(ArgumentError, /casas decimais/)
    end

    it 'recusa texto invalido' do
      expect { described_class.to_money('dez') }.to raise_error(ArgumentError)
    end

    it 'usa a moeda configurada' do
      described_class.default_currency = :usd
      expect(described_class.currency).to eq('USD')
    ensure
      described_class.default_currency = nil
    end
  end

  describe '.transfer' do
    let(:caixa) { create(:ledger_account, name: 'Caixa') }
    let(:banco) { create(:ledger_account, name: 'Banco') }

    before { caixa.inflow!(200) }

    it 'tira da origem e coloca no destino, ligados pelo transfer_id' do
      saida, entrada = described_class.transfer(from: caixa, to: banco, amount: 150, description: 'Deposito')

      expect([caixa.balance, banco.balance]).to eq([Money.from_amount(50, 'BRL'), Money.from_amount(150, 'BRL')])
      expect(saida).to be_outflow
      expect(entrada).to be_inflow
      expect(saida.counterpart).to eq(entrada)
    end

    it 'e idempotente pela idempotency_key' do
      first = caixa.transfer!(to: banco, amount: 10, idempotency_key: 'deposito-1')
      again = caixa.transfer!(to: banco, amount: 10, idempotency_key: 'deposito-1')

      expect(again).to eq(first)
      expect(banco.reload.balance_cents).to eq(1000)
    end

    it 'sem saldo, nao grava nenhuma das pontas' do
      expect { described_class.transfer(from: caixa, to: banco, amount: 201) }.to raise_error(Ledger::InsufficientFunds)
      expect(Ledger::Entry.where.not(transfer_id: nil)).to be_empty
    end

    it 'recusa a mesma conta e moedas diferentes' do
      dolar = create(:ledger_account, currency: 'USD')
      expect { described_class.transfer(from: caixa, to: caixa, amount: 1) }.to raise_error(ArgumentError)
      expect { described_class.transfer(from: caixa, to: dolar, amount: 1) }.to raise_error(Ledger::CurrencyMismatch)
    end

    it 'estornar uma ponta estorna a transferencia inteira' do
      saida, = described_class.transfer(from: caixa, to: banco, amount: 150)
      estorno = saida.reverse!

      expect(estorno.reversal_of).to eq(saida)
      expect(estorno.counterpart.reversal_of).to eq(saida.counterpart)
      expect([caixa.reload.balance_cents, banco.reload.balance_cents]).to eq([20_000, 0])
      expect { saida.counterpart.reverse! }.to raise_error(Ledger::NotReversible)
    end
  end
end
