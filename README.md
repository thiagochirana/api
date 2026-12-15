# Backend API

API JSON base para novos projetos em Rails: autenticação, pagamentos e os
padrões de uma API de produção já prontos, para começar direto pelo domínio.

O que já vem pronto:

- **Contas e autenticação**: cadastro, login por token, confirmação de e-mail,
  recuperação de senha e 2FA (engine `identity`).
- **Pagamentos**: Pix e cartão pelo Mercado Pago, Stripe ou Efi, com fallback
  entre gateways e webhooks (engine `brasil_pagamentos`).
- **Livro contábil**: partidas dobradas, plano de contas em árvore, estornos,
  fechamento de período, DRE e balanço, com valores em `Money` (engine `ledger`).
- **Segurança**: senhas em Argon2id e dados pessoais e de pagamento cifrados no banco.
- **Padrões de API**: versionamento, erros no formato RFC 9457, paginação,
  autorização com Pundit e documentação OpenAPI gerada pelos testes.

Stack: Rails 8.1 (modo `api_only`), Ruby 4.0, PostgreSQL 18+, Redis e Sidekiq.

## Rodando localmente

Requisitos: Ruby (versao em `.ruby-version`), PostgreSQL 18+ e Redis rodando.

```sh
cp .env.example .env   # ajuste o que precisar (lido so em development)
bin/setup     # instala gems, prepara o banco e sobe o servidor
bin/dev       # API (porta 3000) + worker Sidekiq, via Procfile.dev
```

Conexao com o Postgres em dev/test: usa as variaveis padrao do libpq
(`PGHOST`, `PGUSER`, `PGPASSWORD`, `PGPORT`), sem credencial em arquivo.

`bin/rails db:seed` cria `dev@example.com` / `password123`.

## Qualidade

```sh
bin/ci                              # rubocop, brakeman, bundler-audit e rspec (local)
bin/rspec                           # testes + cobertura (coverage/index.html, minimo 95%)
OPENAPI=1 bin/rspec spec/requests   # regenera doc/openapi.yaml a partir dos request specs
```

No GitHub, `.github/workflows/ci.yml` roda em todo pull request e push na `main`:
- **Seguranca:** `bundler-audit` (base de CVEs atualizada a cada execucao) e Brakeman;
- **RSpec** com PostgreSQL de servico; o relatorio de cobertura fica nos artefatos do job.

O Dependabot (`.github/dependabot.yml`) abre PRs semanais de gems e mensais de
GitHub Actions e da imagem Docker.

## Convencoes da API

### Versionamento
Tudo fica em `/api/v1/...` (`app/controllers/api/v1`). Mudanca que quebra contrato = nova versao.

### Requisicoes
- JSON com a chave raiz explicita: `{ "user": { "name": "...", "email": "..." } }`
  (`wrap_parameters` esta desligado).
- Parametros sempre via `params.expect(user: %i[name email])`. Chaves que nao
  estao na lista sao descartadas.
- Idioma pelo header `Accept-Language` (`pt-BR` por padrao, `en` disponivel).

### Respostas de sucesso
```json
{ "data": { "id": 1, "name": "..." } }
{ "data": [ ... ], "meta": { "pagination": { "page": 1, "limit": 20, "count": 42, "pages": 3, "next": 2, "previous": null } } }
```
Listas sao sempre paginadas (`?page=2&limit=50`, limite maximo de 100). A paginacao
tambem vai nos headers `link`, `current-page`, `page-limit`, `total-count` e `total-pages`.

### Erros: RFC 9457 (`application/problem+json`)
```json
{
  "type": "about:blank",
  "title": "Unprocessable Content",
  "status": 422,
  "detail": "Os dados enviados são inválidos.",
  "instance": "/api/v1/users",
  "request_id": "3f0c...",
  "errors": { "email": [{ "code": "taken", "message": "já está em uso" }] }
}
```

| Situacao | Status |
|---|---|
| JSON invalido / falta a chave raiz | 400 |
| Sem token ou token invalido/expirado | 401 (com `WWW-Authenticate: Bearer`) |
| Pundit negou | 403 |
| Registro ou rota inexistente | 404 |
| Validacao do model | 422 |
| Rate limit | 429 |
| Erro inesperado | 500 (reportado ao Sentry) |

### Autenticacao
Fica na engine `engines/identity` (gem local, pronta para virar gem): sessoes
por token, confirmacao de e-mail, recuperacao/troca de senha e 2FA (TOTP).
Endpoints, fluxos e configuracao: [`engines/identity/README.md`](engines/identity/README.md).
Configuracao do app: `config/initializers/identity.rb`.

Token opaco no header `Authorization: Bearer <token>`, obtido em
`POST /api/v1/sessions` (a unica vez que ele aparece). O banco guarda so o
SHA-256; sessoes expiram em 30 dias e as expiradas sao limpas diariamente.
Trocar a senha encerra as outras sessoes.

### Hash e criptografia
- **Argon2id** para o que so precisa ser conferido: senhas e codigos de recuperacao do 2FA.
- **Active Record Encryption (AES-256-GCM)** para o que precisa ser lido de volta:
  nome e e-mail do usuario, IP/user agent das sessoes, segredo do 2FA, todos os
  dados de pagamento (pagador, respostas do gateway, webhooks) e descricao/metadados
  das transacoes do livro contabil.
- Ao criar um model com dado pessoal ou financeiro, declare `encrypts :campo`
  (`deterministic: true` so se precisar buscar por igualdade).
- **As chaves sao o unico jeito de ler esses dados.** Guarde-as em um cofre e
  com backup; perder as chaves = perder os dados.

Em controllers: `allow_unauthenticated_access`, `require_confirmed_email` e
`require_two_factor` (pede o codigo 2FA de novo em acoes sensiveis). Quem ativou
o 2FA so acessa a API depois de validar o codigo no login.

Cadastro (`POST /api/v1/users`) responde `202` sem corpo, exista ou nao conta
com o e-mail (nao revela quem e cliente): conta nova recebe o e-mail de
confirmacao; e-mail ja cadastrado recebe um aviso com o link de redefinir a
senha. Depois o usuario entra com `POST /api/v1/sessions`.

### Pagamentos
Engine `engines/brasil_pagamentos` (independente do app): Pix e cartao, Mercado Pago por
padrao, webhooks em `POST /payments/webhooks/mercado_pago`.

```ruby
pagamento = BrasilPagamentos.pix(amount: 99.90, payer: { email: }, payable: pedido)
BrasilPagamentos.on(:approved) { |pagamento| ... }
```

Detalhes: [`engines/brasil_pagamentos/README.md`](engines/brasil_pagamentos/README.md).
Configuracao do app: `config/initializers/brasil_pagamentos.rb`.

### Livro contabil
Engine `engines/ledger` (independente do app): partidas dobradas, plano de contas
em arvore de qualquer profundidade, transacoes imutaveis (correcao = estorno),
pendentes, fechamento de periodo, DRE e balanco.

```ruby
caixa  = Ledger::Account.create!(name: 'Caixa', kind: :asset, owner: loja)
vendas = Ledger::Account.create!(name: 'Vendas', kind: :revenue, owner: loja, dre_line: :gross_revenue)
caixa.inflow!(150, from: vendas, description: 'Venda #42', source: pedido)
caixa.balance   # => Money (R$ 150,00)
Ledger::Reports::IncomeStatement.new(owner: loja, from: inicio, to: fim).net_income
```

Detalhes: [`engines/ledger/README.md`](engines/ledger/README.md).

### Dinheiro
Valores monetarios sao sempre `Money` (gem `money-rails`, `config/initializers/money.rb`):
coluna `<campo>_cents` (`bigint`) + moeda, e `monetize :<campo>_cents` no model.
Nunca use `float` para dinheiro.

## Como criar um endpoint novo

1. **Rota** em `config/routes.rb`, dentro de `namespace :api { namespace :v1 }`.
2. **Controller** herdando de `Api::V1::BaseController`. Autenticacao ja e
   obrigatoria; para liberar, use `allow_unauthenticated_access only: :acao`.
   Acoes sensiveis: `require_two_factor only: :acao` (e/ou `require_confirmed_email`).
3. **Policy** em `app/policies` (tudo negado por padrao). Toda action precisa
   chamar `authorize` (ou `skip_authorization`), senao o `verify_authorized` falha.
   Em listas, use `policy_scope(Model)`.
4. **Serializer** em `app/serializers` (Alba). Nunca devolva `model.as_json`.
5. **Render**: `render_resource(obj, serializer:)` ou `render_collection(scope, serializer:)`.
6. **Erros**: deixe as excecoes subirem (`find`, `save!`, `authorize`) e o
   `ErrorHandling` as converte. Para casos especificos, use `render_problem(:status, detail:)`.
7. **Request spec** em `spec/requests/api/v1`, usando `auth_headers(user)` e
   `it_behaves_like 'a problem response', :status`.

Exemplo completo: `Api::V1::UsersController` + `UserPolicy` + `UserSerializer`
+ `spec/requests/api/v1/users_spec.rb`.

### N+1
Em dev/test, `strict_loading` esta ligado: carregar uma associacao de uma
colecao sem `includes`/`preload` levanta erro.

### Jobs
Sidekiq (`config/sidekiq.yml`). Jobs recorrentes ficam em `config/schedule.yml` (sidekiq-cron).

### Engines
Codigo reaproveitavel entre projetos fica em `engines/<nome>` como gem local
(`gem '<nome>', path: 'engines/<nome>'`). Os specs ficam em `engines/<nome>/spec`
e rodam junto com os do app (`bin/rspec`).

## Deploy

A imagem do `Dockerfile` serve para os dois processos:

| Processo | Start command |
|---|---|
| web | padrao (`./bin/rails server`; roda `db:prepare` antes) |
| worker | `bundle exec sidekiq -C config/sidekiq.yml` |

Em producao o app **nao sobe** se faltar `DATABASE_URL`, `REDIS_URL`, `APP_HOST`,
`APP_HOSTS`, `FRONTEND_URL`, `MAILTRAP_API_KEY` ou as chaves de criptografia
(`config/initializers/production_check.rb`; `SKIP_PRODUCTION_CHECK=1` pula).

Variaveis de ambiente:

| Variavel | Obrigatoria | Uso |
|---|---|---|
| `RAILS_MASTER_KEY` | sim | conteudo de `config/credentials/production.key` |
| `DATABASE_URL` | sim | PostgreSQL 18 ou superior |
| `REDIS_URL` | sim | Sidekiq e `Rails.cache` |
| `APP_HOST` | sim | host usado nos links de e-mail |
| `AWS_BUCKET`, `AWS_ACCESS_KEY_ID`, `AWS_SECRET_ACCESS_KEY`, `AWS_REGION` | sim | Active Storage (S3) |
| `AWS_ENDPOINT_URL` | nao | storage compativel com S3 fora da AWS (R2, MinIO, Railway Buckets) |
| `MAILTRAP_API_KEY`, `MAILER_FROM` | sim | envio de e-mail |
| `FRONTEND_URL` | sim | base dos links de confirmacao de e-mail e redefinicao de senha |
| `ACTIVE_RECORD_ENCRYPTION_PRIMARY_KEY`, `ACTIVE_RECORD_ENCRYPTION_DETERMINISTIC_KEY`, `ACTIVE_RECORD_ENCRYPTION_KEY_DERIVATION_SALT` | sim (ou em credentials) | cifram dados pessoais e de pagamento; gere com `bin/rails db:encryption:init`. **Sem backup delas, os dados cifrados sao irrecuperaveis** |
| `MERCADO_PAGO_ACCESS_TOKEN` | sim | Access Token (painel do Mercado Pago > Credenciais) |
| `MERCADO_PAGO_WEBHOOK_SECRET` | sim | assinatura secreta dos webhooks (painel > Webhooks) |
| `PAYMENTS_PIX_FALLBACKS` / `PAYMENTS_CARD_FALLBACKS` | nao | ordem dos gateways (ex.: `mercado_pago,efi`); padrao `mercado_pago` |
| `STRIPE_SECRET_KEY` / `STRIPE_WEBHOOK_SECRET` | nao | Stripe (chave secreta e segredo `whsec_` do endpoint) |
| `EFI_CLIENT_ID` / `EFI_CLIENT_SECRET` | nao | Efi: credenciais da aplicacao |
| `EFI_SANDBOX` | nao | `true` = homologacao (padrao fora de producao) |
| `EFI_PIX_KEY` | nao | chave Pix que recebe |
| `EFI_CERTIFICATE` / `EFI_CERTIFICATE_PASSWORD` | nao | certificado da Efi (.p12 em base64 ou caminho) - so Pix |
| `EFI_WEBHOOK_URL` / `EFI_WEBHOOK_SECRET` | nao | `https://<api>/payments/webhooks/efi` e segredo enviado como `?hmac=` |
| `APP_NAME` | nao | nome exibido no app autenticador (padrao `API`) |
| `CORS_ORIGINS` | se houver front web | origens separadas por virgula |
| `APP_HOSTS` | sim | restringe o header Host (protecao contra DNS rebinding) |
| `TRUSTED_PROXIES` | se o proxy usar IP publico | IPs/CIDRs do proxy da plataforma. Confira em staging que `request.remote_ip` traz o IP do cliente: os limites por IP e a lista de IPs da Efi dependem disso |
| `SENTRY_DSN` | recomendado | rastreamento de erros |
| `RAILS_MAX_THREADS`, `WEB_CONCURRENCY`, `SIDEKIQ_CONCURRENCY` | nao | ajuste de performance |

**Memoria:** cada login/troca de senha usa 64 MiB (Argon2id, `Identity.argon2_options`).
Reserve `RAILS_MAX_THREADS x WEB_CONCURRENCY x 64 MiB` alem do uso normal do app
(padrao 3 x 2 = ~384 MiB no pico de logins simultaneos).
