# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger do
  let(:caixa) { create(:ledger_account, name: 'Caixa') }
  let(:vendas) { create(:ledger_account, :revenue, name: 'Vendas') }
  let(:taxas) { create(:ledger_account, :expense, name: 'Taxas') }

  describe '.to_money' do
    it 'converte numeros e strings sem arredondar' do
      expect(described_class.to_money(99.9)).to eq(Money.new(9990, 'BRL'))
      expect(described_class.to_money('10.50')).to eq(Money.new(1050, 'BRL'))
      expect(described_class.to_money(3, 'USD')).to eq(Money.new(300, 'USD'))
    end

    it 'recusa mais casas decimais que a moeda permite e texto invalido' do
      expect { described_class.to_money(10.005) }.to raise_error(ArgumentError, /casas decimais/)
      expect { described_class.to_money('dez') }.to raise_error(ArgumentError)
    end

    it 'recusa Money em outra moeda' do
      expect { described_class.to_money(Money.from_amount(1, 'USD')) }.to raise_error(Ledger::CurrencyMismatch)
    end

    it 'usa a moeda configurada' do
      described_class.configure { it.default_currency = :usd }
      expect(described_class.currency).to eq('USD')
    ensure
      described_class.default_currency = nil
    end
  end

  describe '.post!' do
    it 'grava partidas dobradas que somam zero' do
      transaction = described_class.post!(description: 'Venda #42') do |t|
        t.debit caixa, 99.01
        t.debit taxas, 0.99
        t.credit vendas, 100
      end

      expect(transaction.entries.map(&:amount)).to eq([brl(99.01), brl(0.99), brl(-100)])
      expect(transaction.total).to eq(brl(100))
      expect([caixa.balance, taxas.balance, vendas.balance]).to eq([brl(99.01), brl(0.99), brl(100)])
    end

    it 'recusa transacao que nao fecha' do
      expect do
        described_class.post! do |t|
          t.debit caixa, 100
          t.credit vendas, 99
        end
      end.to raise_error(Ledger::Unbalanced, /diferem em R\$ 1,00/)
    end

    it 'recusa transacao com uma partida so' do
      expect { described_class.post! { it.debit(caixa, 1) } }.to raise_error(Ledger::Unbalanced, /duas partidas/)
    end

    it 'recusa valores nao positivos' do
      expect { described_class.post! { it.debit(caixa, 0) } }.to raise_error(ArgumentError, /positivo/)
    end

    it 'recusa contas de donos diferentes' do
      outra = create(:ledger_account, owner: create(:user))
      expect { described_class.transfer(from: caixa, to: outra, amount: 1) }.to raise_error(Ledger::Error, /dono/)
    end

    it 'recusa conta arquivada' do
      vendas.archive!
      expect { caixa.inflow!(1, from: vendas) }.to raise_error(Ledger::ArchivedAccount)
    end

    it 'e idempotente por dono' do
      first = caixa.inflow!(50, from: vendas, idempotency_key: 'pagamento-1')
      again = caixa.inflow!(50, from: vendas, idempotency_key: 'pagamento-1')

      expect(again).to eq(first)
      expect(caixa.balance).to eq(brl(50))
    end

    it 'guarda origem, autor, tags, metadados e anexos' do
      user = create(:user)
      transaction = caixa.inflow!(10, from: vendas, source: user, created_by: user, tags: { loja: 'Centro' },
                                      metadata: { 'nota' => '123' },
                                      attachments: [{ io: StringIO.new('pdf'), filename: 'nota.pdf' }])

      expect(transaction.reload).to have_attributes(source: user, created_by: user, metadata: { 'nota' => '123' })
      expect(transaction.tags.map { [it.dimension, it.value] }).to eq([%w[loja Centro]])
      expect(ActiveStorage::Attachment.includes(:blob).find_by(record: transaction).filename.to_s).to eq('nota.pdf')
    end

    it 'dentro de outra transacao, uma recusa desfaz so o lancamento' do
      guarded = create(:ledger_account, :guarded)
      ActiveRecord::Base.transaction do
        caixa.inflow!(10, from: vendas)
        expect { guarded.outflow!(1, to: taxas) }.to raise_error(Ledger::InsufficientFunds)
      end

      expect(Ledger::Entry.where(account: guarded)).to be_empty
      expect(caixa.balance).to eq(brl(10))
    end
  end

  describe '.transfer' do
    it 'debita o destino e credita a origem' do
      banco = create(:ledger_account, name: 'Banco')
      caixa.inflow!(200, from: vendas)
      described_class.transfer(from: caixa, to: banco, amount: 150)

      expect([caixa.balance, banco.balance]).to eq([brl(50), brl(150)])
    end
  end

  describe 'dono do livro', :owner_required do
    let(:loja) { create(:user) }

    it 'exige dono na conta e nas operacoes do livro' do
      expect(build(:ledger_account)).not_to be_valid
      expect { Ledger::Account.tree(owner: nil) }.to raise_error(ArgumentError, /dono do livro/)
      expect { described_class.close_period!(owner: nil, through: Date.current) }.to raise_error(ArgumentError)
    end

    it 'funciona normalmente com dono' do
      caixa = create(:ledger_account, owner: loja, name: 'Caixa')
      vendas = create(:ledger_account, :revenue, owner: loja, name: 'Vendas')

      caixa.inflow!(10, from: vendas)
      expect(caixa.balance).to eq(brl(10))
      expect(Ledger::Account.tree(owner: loja).map { it.account.name }).to eq(%w[Caixa Vendas])
    end
  end
end
