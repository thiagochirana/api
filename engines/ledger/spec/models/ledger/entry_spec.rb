# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger::Entry do
  let(:account) { create(:ledger_account) }
  let!(:entry) { account.inflow!(100, description: 'Venda para Ana', metadata: { 'cpf' => '12345678909' }) }

  def stored_value(column)
    described_class.connection.select_value("SELECT #{column} FROM ledger_entries WHERE id = #{entry.id}")
  end

  describe 'imutabilidade' do
    it 'nao pode ser alterado' do
      expect { entry.update!(category: 'outra') }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it 'nao pode ser apagado' do
      expect { entry.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end
  end

  describe 'criptografia em repouso' do
    it 'cifra descricao e metadados' do
      expect(stored_value(:description)).not_to include('Ana')
      expect(stored_value(:metadata)).not_to include('12345678909')
      expect(described_class.find(entry.id)).to have_attributes(description: 'Venda para Ana',
                                                                metadata: { 'cpf' => '12345678909' })
    end
  end

  describe '#reverse!' do
    it 'grava o lancamento oposto e devolve o saldo' do
      reversal = entry.reverse!

      expect(reversal).to have_attributes(direction: 'outflow', amount: entry.amount, reversal_of: entry)
      expect(reversal.description).to eq("Estorno do lancamento ##{entry.id}")
      expect(account.reload.balance_cents).to eq(0)
      expect(entry).to be_reversed
    end

    it 'nao estorna duas vezes' do
      entry.reverse!
      expect { entry.reverse! }.to raise_error(Ledger::NotReversible, /ja estornado/)
    end

    it 'nao estorna um estorno' do
      reversal = entry.reverse!(description: 'Cancelado')
      expect { reversal.reverse! }.to raise_error(Ledger::NotReversible, /estorno/)
    end

    it 'respeita o saldo da conta' do
      account.outflow!(60)
      expect { entry.reverse! }.to raise_error(Ledger::InsufficientFunds)
      expect(entry).not_to be_reversed
    end
  end
end
