# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger::Transaction do
  let(:caixa) { create(:ledger_account, name: 'Caixa') }
  let(:vendas) { create(:ledger_account, :revenue, name: 'Vendas') }
  let(:transaction) { caixa.inflow!(100, from: vendas, description: 'Venda para Ana', metadata: { 'cpf' => '1' }) }

  describe 'status' do
    let(:pending) { caixa.inflow!(10, from: vendas, status: :pending) }

    it 'pendente nao conta no saldo ate ser efetivada' do
      expect(pending.posted_at).to be_nil
      expect(caixa.balance).to eq(brl(0))

      pending.post!
      expect(pending.posted_at).to be_present
      expect(caixa.balance).to eq(brl(10))
    end

    it 'pendente pode ser cancelada' do
      pending.void!
      expect(pending).to be_voided
      expect { pending.post! }.to raise_error(Ledger::InvalidTransition)
    end
  end

  describe '#reverse!' do
    it 'grava a transacao oposta' do
      reversal = transaction.reverse!

      expect(reversal).to have_attributes(reversal_of: transaction,
                                          description: "Estorno da transacao ##{transaction.id}")
      expect(reversal.entries.map(&:amount)).to eq([brl(-100), brl(100)])
      expect([caixa.balance, vendas.balance]).to eq([brl(0), brl(0)])
    end

    it 'nao estorna duas vezes, nem um estorno, nem uma pendente' do
      reversal = transaction.reverse!
      expect { transaction.reverse! }.to raise_error(Ledger::NotReversible, /ja estornada/)
      expect { reversal.reverse! }.to raise_error(Ledger::NotReversible, /estorno/)
      expect { caixa.inflow!(1, from: vendas, status: :pending).reverse! }.to raise_error(Ledger::NotReversible)
    end

    it 'estorna mesmo com a conta arquivada' do
      transaction
      vendas.archive!
      expect { transaction.reverse! }.not_to raise_error
    end
  end

  describe 'imutabilidade' do
    it 'campos do fato nao mudam, partidas sao somente leitura e nada e apagado' do
      expect { transaction.update!(description: 'outra') }.to raise_error(ActiveRecord::ReadonlyAttributeError)
      expect { transaction.entries.first.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
      expect { transaction.destroy }.to raise_error(ActiveRecord::ReadOnlyRecord)
    end

    it 'efetivada ou cancelada nao muda mais de status' do
      expect { transaction.update!(status: :voided) }.to raise_error(ActiveRecord::RecordInvalid, /nao muda mais/)
    end
  end

  describe 'validacoes ao criar direto pelo model' do
    let(:outra_loja) { create(:ledger_account, owner: create(:user)) }

    def build_with(*lines)
      described_class.new.tap do |t|
        lines.each { |account, amount| t.entries.build(account:, amount: brl(amount)) }
      end
    end

    it 'recusa transacao que nao fecha em zero ou com menos de duas partidas' do
      expect(build_with([caixa, 1], [vendas, -0.9])).not_to be_valid
      expect(build_with([caixa, 100]).tap(&:valid?).errors[:entries]).to be_present
      expect(build_with([caixa, 100], [vendas, -100])).to be_valid
    end

    it 'recusa conta de outro dono, moeda diferente da conta e valor zero' do
      expect(build_with([caixa, 100], [outra_loja, -100]).tap(&:valid?).errors[:entries].join).to include('outro dono')

      transaction = build_with([caixa, 100], [vendas, -100])
      transaction.entries.first.amount = Money.from_amount(100, 'USD')
      expect(transaction.tap(&:valid?).errors[:entries].join).to include('USD')
      expect(Ledger::Entry.new(amount: brl(0)).tap(&:valid?).errors[:amount]).to be_present
    end
  end

  it 'cifra descricao e metadados' do
    stored = described_class.connection.select_one("SELECT description, metadata FROM ledger_transactions
                                                    WHERE id = #{transaction.id}")
    expect(stored.values.join).not_to include('Ana')
    expect(described_class.find(transaction.id).description).to eq('Venda para Ana')
  end
end
