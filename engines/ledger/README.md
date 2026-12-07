# Ledger

Livro caixa genérico: **entradas** e **saídas** de dinheiro por conta,
**transferências** entre contas e **estornos**, com o saldo sempre consistente.
Não sabe nada do domínio do app: qualquer model pode ser dono de uma conta
(`owner`) ou origem de um lançamento (`source`).

Valores são `Money` (gem [money-rails](https://github.com/RubyMoney/money-rails)),
guardados em centavos (`bigint`) junto com a moeda. Depende só de Rails e
money-rails. Hoje vive em `engines/ledger` como gem local
(`gem 'ledger', path: 'engines/ledger'`).

## Instalação no app

Não tem rotas: é só uma biblioteca de models. As migrações rodam com
`bin/rails db:migrate`. Tabelas: `ledger_accounts` e `ledger_entries`.

A moeda padrão das contas vem do money-rails (`config/initializers/money.rb`,
`default_currency = :brl`). Para trocar só no ledger:

```ruby
Ledger.configure { |config| config.default_currency = :usd }
```

## Uso

```ruby
caixa = Ledger::Account.create!(name: 'Caixa', owner: loja)   # owner: opcional, qualquer model
banco = Ledger::Account.create!(name: 'Banco', owner: loja)

# Saldo inicial é uma entrada (contas nascem com saldo zero).
caixa.inflow!(500, description: 'Saldo inicial')

caixa.inflow!(150, description: 'Venda #42', category: 'vendas', source: pedido)
caixa.outflow!('40.10', description: 'Frete', category: 'logistica',
                        occurred_at: 2.days.ago)           # data do fato; padrão: agora
caixa.outflow!(Money.from_amount(30), metadata: { nota: '123' })

caixa.balance                 # => Money (R$ 579,90)
caixa.balance.format          # => "R$ 579,90"

Ledger.transfer(from: caixa, to: banco, amount: 300, description: 'Depósito')
# ou caixa.transfer!(to: banco, amount: 300)              # => [saída, entrada]
```

Valores aceitos: `Money`, `Integer`, `BigDecimal`, `Float` ou `String`
(`"10.50"`, com ponto). Valor com mais casas decimais que a moeda (`10.005`) é
`ArgumentError`: nada é arredondado sem você saber. `Money` em outra moeda é
`Ledger::CurrencyMismatch`.

### Lançamentos (`Ledger::Entry`)

| Campo | |
|---|---|
| `direction` | `inflow` (entrada) ou `outflow` (saída) |
| `amount` | `Money`, sempre positivo. `signed_amount` é negativo nas saídas |
| `balance_after` | saldo da conta logo depois do lançamento (na ordem em que foram gravados) |
| `occurred_at` | data do fato; pode ser retroativa |
| `category` | texto livre (`vendas`, `impostos`...), em claro para relatórios |
| `description`, `metadata` | **cifrados** em repouso (podem ter dados de clientes) |
| `source` | polimórfico: o que gerou o lançamento (pagamento, pedido...) |
| `transfer_id` | liga as duas pontas de uma transferência (`counterpart`) |
| `reversal_of` | lançamento estornado por este |

**Lançamentos são imutáveis.** `update` e `destroy` levantam
`ActiveRecord::ReadOnlyRecord`; uma conta com lançamentos não pode ser apagada.
Para corrigir um erro, estorne:

```ruby
estorno = lancamento.reverse!(description: 'Cobrança duplicada')  # lançamento no sentido oposto
lancamento.reversed?   # => true
```

Numa transferência, estornar qualquer ponta estorna as duas. Um estorno não
pode ser estornado, e o mesmo lançamento não é estornado duas vezes
(`Ledger::NotReversible`).

### Saldo negativo

Por padrão, uma saída maior que o saldo levanta `Ledger::InsufficientFunds` e
nada é gravado (em transferências, nenhuma das pontas). Contas que podem ficar
negativas: `allow_negative_balance: true`.

### Idempotência

Para não lançar duas vezes o mesmo evento (webhook repetido, job reexecutado),
passe `idempotency_key:`. Repetir a chave na mesma conta devolve o lançamento
já gravado, sem lançar de novo:

```ruby
BrasilPagamentos.on(:approved) do |pagamento|
  caixa.inflow!(Money.new(pagamento.amount_cents, pagamento.currency),
                source: pagamento, category: 'vendas', idempotency_key: "pagamento-#{pagamento.id}")
end
```

### Relatórios

```ruby
caixa.summary(from: 1.month.ago, to: Time.current)   # => { inflow:, outflow:, net: } em Money
caixa.balance_at(Date.new(2026, 1, 31).end_of_day)   # saldo pela data do fato
caixa.statement(from: 1.month.ago)                   # extrato ordenado por occurred_at
caixa.entries.in_category('vendas').occurred_between(inicio, fim)
caixa.entries.outflow.group(:category).sum(:amount_cents)   # centavos por categoria
```

## Concorrência

Toda escrita trava a conta (`SELECT ... FOR UPDATE`) antes de ler o saldo, e as
transferências travam as duas contas em ordem de id (sem deadlock entre A→B e
B→A). O saldo em `ledger_accounts.balance_cents` e o `balance_after` de cada
lançamento ficam sempre coerentes. Nunca altere `balance_cents` diretamente.

O banco também garante: valor positivo (`CHECK`), sentido válido, um único
estorno por lançamento e `idempotency_key` única por conta.

## Testes

Specs em `engines/ledger/spec` (rodam com `bin/rspec` do app).
Factory: `:ledger_account` (trait `:overdraft` = aceita saldo negativo).

## Para extrair como gem

Mesmos passos da engine Identity (`engines/identity/README.md`): app dummy para
os specs, `ledger:install:migrations` no lugar do append de migrações.
