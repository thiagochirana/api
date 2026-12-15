# Ledger

Livro contábil genérico em **partidas dobradas** (double-entry): plano de contas
em árvore de qualquer profundidade, transações que sempre fecham em zero,
fechamento de período, **DRE** e **balanço**. Serve do caixa mais simples
("entrou, saiu, por categoria") até a contabilidade gerencial completa.

Valores são `Money` (gem [money-rails](https://github.com/RubyMoney/money-rails)),
guardados em centavos (`bigint`) com a moeda. Depende só de Rails, money-rails e
PostgreSQL. Não sabe nada do app: qualquer model pode ser dono das contas
(`owner`), origem de uma transação (`source`) ou autor dela (`created_by`).

**Todo livro tem dono** (empresa, loja, usuário...): conta sem `owner` é
inválida e `owner: nil` em relatórios/fechamento levanta `ArgumentError`. Assim
um esquecimento não mistura dados de clientes diferentes. Para um app de um
cliente só, libere o livro global:

```ruby
Ledger.configure { it.allow_global_book = true }   # permite owner: nil
```

Quando a Ledger ganhar endpoints, autorize pelo dono (Pundit: a conta/transação
pertence à empresa do usuário) e filtre as consultas por `owner`.

## Conceitos

| | |
|---|---|
| **Conta** (`Ledger::Account`) | Item do plano de contas: Caixa, Vendas › Pix, Despesas › Pessoal › Salários... |
| **Transação** (`Ledger::Transaction`) | O fato: uma venda, um pagamento, um estorno |
| **Partida** (`Ledger::Entry`) | O valor de uma transação em uma conta: **débito +**, **crédito −** |

Toda transação tem 2 ou mais partidas e **a soma é zero** (por moeda). Assim o
dinheiro nunca aparece nem some: se entrou no caixa, saiu de algum lugar (uma
receita, um empréstimo, outra conta).

Tipos de conta e o sentido "natural" do saldo:

| `kind` | | Cresce com |
|---|---|---|
| `asset` | ativo (caixa, banco, a receber) | débito |
| `liability` | passivo (fornecedores, empréstimos) | crédito |
| `equity` | patrimônio líquido (capital, lucros acumulados) | crédito |
| `revenue` | receita | crédito |
| `expense` | despesa | débito |

Os saldos são sempre mostrados no sentido natural: receita com vendas é
positiva, despesa com gastos é positiva.

## Plano de contas

A engine não cria contas: cada app (ou cada dono) monta o seu.

```ruby
caixa    = Ledger::Account.create!(name: 'Caixa', kind: :asset, owner: loja)
receitas = Ledger::Account.create!(name: 'Receitas', kind: :revenue, owner: loja, dre_line: :gross_revenue)
vendas   = receitas.children.create!(name: 'Vendas')        # herda tipo, moeda, dono e linha do DRE
pix      = vendas.children.create!(name: 'Pix', code: '3.1.01')
despesas = Ledger::Account.create!(name: 'Despesas', kind: :expense, owner: loja,
                                   dre_line: :operating_expenses)
despesas.children.create!(name: 'Pessoal').children.create!(name: 'Salários')   # quantos níveis quiser

Ledger::Account.tree(owner: loja).each { |node| puts "#{'  ' * node.depth}#{node.account.name}" }
```

Editar é simples, e o histórico continua fazendo sentido:

| Ação | Como | Regra |
|---|---|---|
| Renomear | `conta.update!(name:, code:)` | livre |
| Nova subcategoria | `conta.children.create!(name:)` | em qualquer nível, mesmo em conta com lançamentos |
| Mover galho | `conta.move_to(nova_mae)` (`nil` = raiz) | mesmo tipo, moeda e dono; não pode ir para dentro do próprio galho |
| Reordenar | `conta.update!(position: 2)` | livre |
| Tirar de uso | `conta.archive!` / `unarchive!` | não recebe lançamentos novos; histórico fica |
| Apagar | `conta.destroy` | só sem filhas e sem lançamentos |
| Mudar tipo/moeda | `conta.update!(kind:)` | só sem filhas e sem lançamentos |

`dre_line` pode ficar em qualquer nível e é herdada pelas filhas
(`conta.effective_dre_line`). Mover um galho muda também os relatórios
passados: eles agrupam pela árvore atual.

Contas com filhas também aceitam lançamentos: `balance` é o consolidado (a
conta e todo o galho) e `own_balance` só o que foi lançado nela.

## Lançar

```ruby
Ledger.post!(description: 'Venda #42', source: pagamento, created_by: usuario,
             occurred_at: Time.current,                       # competência; padrão: agora
             idempotency_key: "pagamento-#{pagamento.id}",    # repetir devolve a mesma transação
             tags: { loja: 'Centro' }, metadata: { pedido: 42 },
             attachments: [params[:nota]]) do |t|
  t.debit  gateway_a_receber, 99.01
  t.debit  taxas,              0.99
  t.credit pix,              100.00
end

# Atalhos de duas partidas:
caixa.inflow!(150, from: vendas)                 # débito caixa, crédito vendas
caixa.outflow!(40, to: frete)                    # débito frete, crédito caixa
Ledger.transfer(from: caixa, to: banco, amount: 300)
```

É tudo ou nada: se não fechar em zero, se o período estiver fechado, se uma
conta protegida ficaria negativa ou se uma conta estiver arquivada, nada é
gravado. Isso vale também dentro de uma transação do app, porque o lançamento
roda num savepoint.

Valores aceitos: `Money`, `Integer`, `BigDecimal`, `Float` ou `String` com ponto
(`"10.50"`). Mais casas decimais que a moeda permite (`10.005`) é
`ArgumentError`: nada é arredondado sem você saber.

### Pendentes, estornos e saldo protegido

```ruby
reserva = carteira.outflow!(70, to: compras, status: :pending)   # reserva saldo, ainda não efetivada
carteira.balance             # efetivado
carteira.available_balance   # efetivado - reservas pendentes
reserva.post!                # efetiva
reserva.void!                # ou cancela e libera o saldo

transacao.reverse!(description: 'Cobrança duplicada')           # transação oposta; nada é apagado
```

Contas com `allow_negative_balance: false` (carteira, caixa físico) nunca ficam
negativas: `Ledger::InsufficientFunds`. As demais podem ficar.

Uma transação nunca muda depois de gravada: só o status muda (`pending` →
`posted`/`voided`). A correção é o estorno, e uma transação só pode ser
estornada uma vez.

### Integração com pagamentos

```ruby
BrasilPagamentos.on(:approved) do |pagamento|
  Ledger.post!(source: pagamento, idempotency_key: "pagamento-#{pagamento.id}",
               description: "Pagamento #{pagamento.reference}") do |t|
    t.debit  gateway_a_receber, pagamento.amount   # Money ou numero na moeda da conta
    t.credit vendas_pix,        pagamento.amount
  end
end
```

## Consultas e relatórios

```ruby
conta.balance                          # consolidado, Money
conta.balance(at: 1.month.ago)         # em uma data (pela competência)
conta.own_balance
extrato = conta.statement(from: 1.month.ago, to: Time.current)
extrato.opening / extrato.lines.each { |l| l.entry; l.balance } / extrato.closing

dre = Ledger::Reports::IncomeStatement.new(owner: loja, from: Date.new(2026, 1, 1), to: Date.new(2026, 1, 31),
                                           tags: { loja: 'Centro' })   # tags: opcional
dre.rows          # [[:gross_revenue, Money], [:deductions, Money], [:net_revenue, Money], ...]
dre.net_income
dre.breakdown     # { operating_expenses: [[conta, Money], ...], ... }

balanco = Ledger::Reports::BalanceSheet.new(owner: loja, at: Date.new(2026, 12, 31))
balanco.to_h      # { assets:, liabilities:, equity:, result_of_period: }
balanco.balanced? # ativo = passivo + PL + resultado
balanco.accounts(:asset)   # árvore com o saldo de cada conta
```

Linhas do DRE (`dre_line`), com o sinal do resultado (receitas positivas e
reduções negativas):

```
gross_revenue        (+) Receita bruta
deductions           (−) Deduções (impostos sobre vendas, devoluções)
                     (=) Receita líquida            net_revenue
costs                (−) Custos (CMV/CSP)
                     (=) Lucro bruto                gross_profit
operating_expenses   (−) Despesas operacionais
                     (=) Resultado operacional      operating_result
financial_result     (±) Resultado financeiro
                     (=) Resultado antes dos impostos   result_before_taxes
income_taxes         (−) IR/CSLL
unclassified         (±) Receitas/despesas sem linha (classifique!)
                     (=) Lucro líquido              net_income
```

O DRE é por competência (`occurred_at`) e deixa de fora as transações
pendentes, as canceladas e o encerramento do exercício. É um relatório
gerencial: o DRE fiscal e o SPED continuam com a contabilidade.

## Fechamento

```ruby
Ledger.close_period!(owner: loja, through: Date.new(2026, 1, 31), closed_by: usuario)
Ledger.close_fiscal_year!(owner: loja, year_end: Date.new(2026, 12, 31),
                          retained_earnings: lucros_acumulados, closed_by: usuario)
```

- **Fechar um período** grava um snapshot do saldo de cada conta movimentada e
  impede lançamentos com `occurred_at` até aquela data. Correções viram
  lançamentos no período aberto. Não fecha se houver pendentes no período.
- **Encerrar o exercício** zera as receitas e despesas contra a conta de
  patrimônio líquido informada (transação `closing: true`) e fecha o período.

Saldo = último snapshot + partidas posteriores. Como só existe snapshot de
período fechado, ele nunca fica desatualizado. O histórico de fechamentos
(quem fechou, quando e até que data) fica em `Ledger::Period`.

## Garantias e concorrência

Tudo em Ruby, no padrão Rails (validações, `readonly`, `attr_readonly` e travas
do ActiveRecord); o banco só tem chaves estrangeiras, `NOT NULL` e índices únicos.

- toda transação tem 2+ partidas, nas contas do mesmo dono e na moeda de cada
  conta, e soma zero por moeda (validação do `Ledger::Transaction`);
- partidas são somente leitura; transações não são apagadas e só mudam de
  status a partir de `pending`;
- nada entra em período fechado (checado sob a trava do livro);
- conta filha com tipo, moeda e dono da mãe, sem ciclos na árvore.

Essas regras valem para o que passa pelos models. `update_all`, `delete_all`
e SQL direto não passam por elas: não use nas tabelas `ledger_*`.

Concorrência (travas `SELECT ... FOR SHARE/FOR UPDATE` do ActiveRecord, liberadas
no fim da transação):

- **Livro (`Ledger::Book`):** cada dono tem uma linha em `ledger_books`, com a
  data até onde o período está fechado. Lançamentos travam o livro em modo
  compartilhado (rodam em paralelo entre si); fechamento e mudança de mãe de
  uma conta travam em modo exclusivo (esperam os lançamentos em andamento).
- **Contas protegidas:** cada lançamento trava também as contas com
  `allow_negative_balance: false`, em ordem de id. As outras contas, como as de
  receita, que aparecem em toda venda, não são travadas.

## Fora do escopo (módulos futuros, que lançam via `Ledger.post!`)

Contas a pagar/receber por título (vencimento, parcelas, baixa), conciliação
bancária, estoque/CMV, imobilizado/depreciação, câmbio na mesma transação,
orçamento, obrigações fiscais (SPED, ECF).

## Testes

Specs em `engines/ledger/spec` (rodam com `bin/rspec` do app). Factory
`:ledger_account` (traits `:liability`, `:equity`, `:revenue`, `:expense`,
`:guarded`); helpers em `spec/support/ledger_helpers.rb`.

## Para extrair como gem

Mesmos passos da engine Identity (`engines/identity/README.md`): app dummy para
os specs, `ledger:install:migrations` no lugar do append de migrações.
