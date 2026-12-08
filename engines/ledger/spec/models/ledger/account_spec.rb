# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Ledger::Account do
  let(:despesas) { create(:ledger_account, :expense, name: 'Despesas', dre_line: :operating_expenses) }
  let(:caixa) { create(:ledger_account, name: 'Caixa') }

  describe 'arvore' do
    it 'aceita qualquer profundidade, herdando tipo, moeda, dono e linha do DRE' do
      salarios = despesas.children.create!(name: 'Pessoal').children.create!(name: 'CLT')
                         .children.create!(name: 'Salarios')

      expect(salarios).to have_attributes(kind: 'expense', currency: 'BRL', dre_line: nil)
      expect(salarios.effective_dre_line).to eq('operating_expenses')
      expect(salarios.ancestors.map(&:name)).to eq(%w[CLT Pessoal Despesas])
    end

    it '.tree lista as contas em ordem, com a profundidade' do
      pessoal = despesas.children.create!(name: 'Pessoal', position: 2)
      despesas.children.create!(name: 'Aluguel', position: 1)
      pessoal.children.create!(name: 'Salarios')

      expect(described_class.tree.map { [it.account.name, it.depth] })
        .to eq([['Despesas', 0], ['Aluguel', 1], ['Pessoal', 1], ['Salarios', 2]])
      expect(pessoal.subtree.map { it.account.name }).to eq(%w[Pessoal Salarios])
      expect([despesas.root?, pessoal.leaf?]).to eq([true, false])
    end

    it 'nomes sao unicos entre irmas' do
      despesas.children.create!(name: 'Taxas')
      expect(despesas.children.build(name: 'Taxas')).not_to be_valid
      expect(create(:ledger_account, :expense).children.build(name: 'Taxas')).to be_valid
    end

    it '#move_to move o galho inteiro' do
      pessoal = despesas.children.create!(name: 'Pessoal')
      salarios = pessoal.children.create!(name: 'Salarios')
      administrativo = create(:ledger_account, :expense, name: 'Administrativo')

      pessoal.move_to(administrativo)
      expect(salarios.reload.ancestors.map(&:name)).to eq(%w[Pessoal Administrativo])
    end

    it 'nao move para dentro do proprio galho' do
      pessoal = despesas.children.create!(name: 'Pessoal')
      salarios = pessoal.children.create!(name: 'Salarios')

      expect { despesas.move_to(salarios) }.to raise_error(ActiveRecord::RecordInvalid, /proprio galho/)
    end

    it 'nao mistura tipos na mesma arvore' do
      expect { caixa.move_to(despesas) }.to raise_error(ActiveRecord::RecordInvalid, /mesmo tipo/)
    end

    it 'tipo e moeda nao mudam depois de ter lancamentos' do
      receita = create(:ledger_account, :revenue)
      caixa.inflow!(1, from: receita)

      expect { caixa.update!(kind: :expense) }.to raise_error(ActiveRecord::RecordInvalid, /nao mudam/)
    end

    it 'renomear e arquivar sao livres' do
      despesas.update!(name: 'Despesas gerais', code: '4.1')
      despesas.archive!
      expect(described_class.active).not_to include(despesas)

      despesas.unarchive!
      expect(described_class.active).to include(despesas)
    end

    it 'nao apaga conta com filhas ou lancamentos' do
      despesas.children.create!(name: 'Pessoal')
      expect { despesas.destroy }.to raise_error(ActiveRecord::DeleteRestrictionError)
    end

    it 'recusa moeda desconhecida' do
      expect(build(:ledger_account, currency: 'XYZ')).not_to be_valid
    end
  end

  describe 'saldos' do
    let(:vendas) { create(:ledger_account, :revenue, name: 'Vendas') }

    it 'consolidado soma o galho; own_balance so a conta' do
      pessoal = despesas.children.create!(name: 'Pessoal')
      caixa.inflow!(500, from: vendas)
      caixa.outflow!(100, to: pessoal)
      caixa.outflow!(30, to: despesas)

      expect([despesas.balance, despesas.own_balance, pessoal.balance]).to eq([brl(130), brl(30), brl(100)])
      expect(vendas.balance).to eq(brl(500)) # receita no sentido natural (credito)
    end

    it 'saldo em uma data considera a data do fato' do
      caixa.inflow!(100, from: vendas, occurred_at: 3.days.ago)
      caixa.inflow!(50, from: vendas)

      expect(caixa.balance(at: 1.day.ago)).to eq(brl(100))
    end

    it 'conta protegida nao fica negativa, e pendentes reservam saldo' do
      carteira = create(:ledger_account, :guarded)
      carteira.inflow!(100, from: vendas)
      carteira.outflow!(70, to: despesas, status: :pending)

      expect([carteira.balance, carteira.available_balance]).to eq([brl(100), brl(30)])
      expect { carteira.outflow!(31, to: despesas) }.to raise_error(Ledger::InsufficientFunds, /R\$ -1,00/)
    end

    it 'conta comum pode ficar negativa' do
      caixa.outflow!(10, to: despesas)
      expect(caixa.balance).to eq(brl(-10))
    end

    it '#statement traz saldo de abertura, saldo apos cada partida e fechamento' do
      caixa.inflow!(100, from: vendas, occurred_at: 10.days.ago)
      caixa.outflow!(30, to: despesas, occurred_at: 2.days.ago)
      caixa.inflow!(5, from: vendas, occurred_at: 1.day.ago)

      statement = caixa.statement(from: 5.days.ago)
      expect(statement.opening).to eq(brl(100))
      expect(statement.lines.map(&:balance)).to eq([brl(70), brl(75)])
      expect(statement.closing).to eq(brl(75))
      expect(statement.lines.first.entry.natural_amount).to eq(brl(-30))
    end
  end
end
