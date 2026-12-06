# BrasilPagamentos

Engine de pagamentos **Pix** e **cartao** (credito/debito), independente de
gateway, com recebimento de **webhooks** e **fallback** entre gateways.

| Gateway | Pix | Cartao | Webhook |
|---|---|---|---|
| `:mercado_pago` (padrao) | sim | credito/debito, parcelado | `x-signature` (HMAC) |
| `:stripe` | sim | credito/debito a vista (parcelado: `UnsupportedOperation`) | `Stripe-Signature` (HMAC) |
| `:efi` | sim (API Pix, mTLS) | credito, parcelado | `?hmac=` + IP de origem |
| `:fake` | sim | sim | - (desenvolvimento) |

Nao depende de nada do app nem de outras engines: so Rails. O HTTP com o
gateway usa `Net::HTTP` (sem SDK). Hoje vive em `engines/brasil_pagamentos` como gem
local (`gem 'brasil_pagamentos', path: 'engines/brasil_pagamentos'`).

## Instalacao no app

```ruby
# config/routes.rb
mount BrasilPagamentos::Engine, at: '/payments'   # webhooks: POST /payments/webhooks/<gateway>

# config/initializers/brasil_pagamentos.rb  (todas as opcoes: lib/brasil_pagamentos.rb)
BrasilPagamentos.configure do |config|
  config.default_gateway = :mercado_pago
  config.queue = :critical                # fila do job dos webhooks
  config.fallbacks = { pix: %i[mercado_pago efi], card: %i[mercado_pago stripe] }
  config.gateways[:mercado_pago] = { access_token: ..., webhook_secret: ... }
  config.gateways[:stripe] = { secret_key: ..., webhook_secret: ... }
  config.gateways[:efi] = {
    client_id: ..., client_secret: ..., sandbox: false, pix_key: ...,
    certificate: ..., certificate_password: ...,       # .p12/.pem: caminho ou base64 (so Pix)
    webhook_url: 'https://<api>/payments/webhooks/efi', webhook_secret: ...
  }
end
```

Gateways sem credenciais sao pulados no fallback, entao da para configurar so
os que for usar.

Tabelas: `brasil_pagamentos_payments` e `brasil_pagamentos_webhook_events` (migracoes rodam com
`bin/rails db:migrate`).

Dados sensiveis sao cifrados em repouso (Active Record Encryption, AES-256-GCM):
`payer` (e-mail, nome, CPF/CNPJ), `metadata`, `gateway_response`, `attempts`,
`next_action` e o `payload` dos webhooks. Sao colunas `text` com JSON cifrado:
leia pelo model; consultas SQL nesses campos (`payer->>'email'`) nao funcionam.
O app precisa das chaves (`bin/rails db:encryption:init`). Dados de cartao
nunca chegam a engine: o front gera um token no gateway.

## Gerar pagamentos

```ruby
# Pix
pagamento = BrasilPagamentos.pix(
  amount: 99.90,                                       # reais (Numeric, String ou BigDecimal)
  payer: { email: 'ana@exemplo.com', first_name: 'Ana', document: '123.456.789-09' },
  payable: pedido,                                     # opcional: qualquer model do app
  description: 'Pedido #42',                           # opcional
  expires_in: 30.minutes                               # opcional (Mercado Pago: 30 min a 30 dias; padrao 24h)
)
pagamento.pix_qr_code         # "copia e cola"
pagamento.pix_qr_code_image   # pronto para <img src>: data URI (MP: PNG, Efi: SVG) ou URL (Stripe)
pagamento.pix_ticket_url      # pagina do gateway com QR code e instrucoes
pagamento.pending?            # true ate o webhook confirmar

# Cartao: o front gera o token com o SDK do gateway (MercadoPago.js/Brick,
# Stripe.js -> PaymentMethod "pm_...", payment-token-efi) e envia ao backend.
pagamento = BrasilPagamentos.card(
  amount: 150,
  token: params[:token],               # vale uma vez; para fallback: { mercado_pago: '...', stripe: 'pm_...' }
  payment_method_id: params[:payment_method_id], # bandeira; exigida so pelo Mercado Pago
  installments: 3,
  payer: { email: 'ana@exemplo.com' },
  payable: pedido
  # card_type: :debit_card
)
pagamento.approved? / pagamento.failed? / pagamento.processing?
pagamento.status_detail             # ex.: "rejected_by_issuer"
pagamento.next_action               # 3DS: { type: 'redirect', url: } ou { type: 'client_sdk', client_secret: } (Stripe)

pagamento.refund!(amount: 30)       # parcial; sem amount = o que falta
pagamento.cancel!                   # so pendente/processando (ex.: Pix nao pago)
pagamento.sync!                     # busca o estado no gateway
```

Erros: `BrasilPagamentos::GatewayError` (`rejected?` = o gateway recusou o pedido, ex.:
token invalido; senao e falha temporaria e o pagamento continua `pending`),
`BrasilPagamentos::ConfigurationError`. Cartao recusado pelo banco **nao** levanta erro:
volta como `failed`. `BrasilPagamentos::UnsupportedOperation`: o gateway nao oferece a
operacao (ex.: Stripe parcelado, Efi debito).

`next_action` preenchido = o pagamento espera o cliente (autenticacao 3DS):
redirecione para a `url`, ou, na Stripe, conclua no front com
`stripe.handleNextAction({ clientSecret })`. O resultado chega por webhook.

### Fallback

Com `BrasilPagamentos.fallbacks` (e sem `gateway:` na chamada), se um gateway falhar a
engine tenta o proximo **no mesmo pagamento**, com nova chave de idempotencia.
Cada falha fica em `pagamento.attempts`. Passa adiante quando:

- o gateway nao esta configurado ou nao oferece a operacao;
- **Pix**: qualquer falha que nao seja recusa do pedido (4xx) - um QR code
  gerado e nao pago so expira;
- **cartao**: so quando o pedido **com certeza nao chegou** a ser processado
  (nao conectou, 429, 503). Timeout de leitura ou 500 podem ter cobrado: a
  engine para e deixa `pending` (o webhook/`sync!` resolve) para nao cobrar
  duas vezes. Cartao recusado pelo banco tambem nao passa adiante.

Token de cartao e de cada gateway: sem o Hash `token: { gateway: token }`,
so o primeiro gateway e usado. `gateway: :stripe` forca um gateway, sem fallback.

No app (`payable`): `has_many :payments, as: :payable, class_name: 'BrasilPagamentos::Payment'`.

### Status

`pending`, `processing`, `approved`, `failed`, `canceled`, `expired`,
`refunded`, `partially_refunded`, `charged_back`. O detalhe do gateway fica em
`status_detail` e a resposta completa em `gateway_response`.

## Reagir a mudancas (aprovado, recusado...)

```ruby
# config/initializers/brasil_pagamentos.rb
BrasilPagamentos.on(:approved) { |pagamento| PedidoPagoJob.perform_later(pagamento.payable) }
BrasilPagamentos.on(:status_changed) { |pagamento| Rails.logger.info("pagamento #{pagamento.id}: #{pagamento.status}") }
```

Disparado depois do commit, uma vez por mudanca de status, venha ela da
criacao, de `refund!`/`cancel!` ou de um webhook. Roda no processo que mudou o
status: coloque trabalho pesado em jobs. Tambem disponivel como
`ActiveSupport::Notifications` (`approved.brasil_pagamentos`, `status_changed.brasil_pagamentos`).

## Webhooks

Uma rota por gateway: `POST /payments/webhooks/<gateway>` (aceita sufixos, ex.:
`/efi/pix`). Em todos: valida a origem (`401` se invalida), registra em
`brasil_pagamentos_webhook_events` ignorando repetidas, responde `200` na hora e o
`BrasilPagamentos::ProcessWebhookEventJob` busca o estado atual de cada recurso no
gateway (nunca confia no corpo) e atualiza os pagamentos.

### Mercado Pago

1. No painel do Mercado Pago: *Suas integracoes > aplicacao > Webhooks*, URL
   `https://<api>/payments/webhooks/mercado_pago`, evento **Order (Mercado Pago)**.
   Configure teste e producao. Copie a **assinatura secreta** para
   `MERCADO_PAGO_WEBHOOK_SECRET`.
2. O que a engine faz a cada notificacao:
   - valida o `x-signature` (HMAC-SHA256 de `id:<data.id>;request-id:<x-request-id>;ts:<ts>;`,
     comparacao em tempo constante): invalida -> `401`;
   - registra em `brasil_pagamentos_webhook_events` e ignora entregas repetidas (`x-request-id`);
   - responde `200` na hora e processa em `BrasilPagamentos::ProcessWebhookEventJob`;
   - o job busca a order na API (nao confia no corpo do webhook) e atualiza o
     pagamento, achando-o pelo id da order ou pela `external_reference`.
     Gateway fora do ar: o job tenta de novo.
3. Teste: crie um pagamento com credenciais de teste e acompanhe as entregas em
   *Webhooks* no painel (ou "Simular notificacao").

### Stripe

Dashboard > Developers > Webhooks: `https://<api>/payments/webhooks/stripe`,
eventos `payment_intent.*`, `charge.refunded`, `charge.dispute.created`. O
segredo `whsec_...` vai em `webhook_secret`. Valida `Stripe-Signature`
(tolerancia de 5 min).

### Efi

A Efi nao assina o corpo. A engine exige o segredo na URL (`?hmac=`) e, por
padrao, o IP de origem publicado pela Efi (`allowed_ips:`; `[]` desliga - use
se o proxy nao repassa o IP real).

- **Pix**: registre uma vez (e ao trocar a URL):
  `bin/rails runner 'BrasilPagamentos.gateway(:efi).register_pix_webhook!'`
- **Cartao**: a URL vai em cada cobranca (`notification_url`); a Efi manda um
  token, que o job consulta para achar as cobrancas.

## Outro gateway

```ruby
class MeuGateway < BrasilPagamentos::Gateways::Base
  def initialize(api_key:) = @api_key = api_key
  def create_pix(payment, expires_in:)    = ... # => BrasilPagamentos::Gateways::Response
  def create_card(payment, token:, installments:, card_type:, payment_method_id: nil) = ...
  def fetch(id) = ...
  def refund(payment, amount_cents:, idempotency_key:) = ...
  def cancel(payment, idempotency_key:) = ...
  def verify_webhook!(request) = ... # => BrasilPagamentos::Gateways::Notification ou raise BrasilPagamentos::InvalidSignature
  # opcionais: syncable?(notification), responses_for(topic, resource_ids)
end

BrasilPagamentos.register_gateway(:meu_gateway, MeuGateway)
BrasilPagamentos.gateways[:meu_gateway] = { api_key: ENV['MEU_GATEWAY_KEY'] }
BrasilPagamentos.pix(amount: 10, payer: { email: 'a@b.com' }, gateway: :meu_gateway)
```

`Response.status` deve ser um dos status acima. Erros de HTTP: use
`BrasilPagamentos::HttpClient` (ja classifica falhas "nao enviadas" como
`GatewayError#unprocessed?`, que liberam o fallback de cartao). Cada pagamento guarda o gateway
em que foi criado: trocar o padrao nao afeta os pagamentos antigos.

## Desenvolvimento e testes sem rede

`BrasilPagamentos.default_gateway = :fake` (ou `gateway: :fake` por chamada):

- Pix fica `pending`; `BrasilPagamentos::Gateways::Fake.pay!(pagamento)` simula o pagamento;
- cartao aprova, a menos que o token seja `BrasilPagamentos::Gateways::Fake::REJECTED_TOKEN`.

Specs em `engines/brasil_pagamentos/spec` (rodam com `bin/rspec` do app, WebMock para os
gateways). Helpers em `spec/support/brasil_pagamentos_helpers.rb`:
`stub_mercado_pago`, `mercado_pago_order`, `mercado_pago_webhook_headers`, `stub_json`,
`stripe_intent`, `stripe_webhook_headers`, `stub_efi_tokens`.
Factory: `:brasil_pagamentos_payment`.

## Para extrair como gem

Mesmos passos da engine Identity (`engines/identity/README.md`): app dummy para
os specs, `brasil_pagamentos:install:migrations` no lugar do append de migracoes.
