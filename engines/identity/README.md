# Identity

Engine de autenticacao para APIs Rails 8.1 (API only). Hoje vive em
`engines/identity` como gem local (`gem 'identity', path: 'engines/identity'`);
foi escrita para virar uma gem sem mudar o app.

- Sessoes por token opaco (`Authorization: Bearer`), uma por dispositivo, so o SHA-256 no banco
- Confirmacao de e-mail (Action Mailer + `generates_token_for`)
- Recuperacao de senha ("esqueci a senha") e troca de senha logado
- Encerramento das outras sessoes quando a senha muda
- Sessao expira no prazo maximo (`session_ttl`, 30 dias) ou parada (`session_idle_timeout`, 7 dias)
- 2FA opcional (TOTP + codigos de recuperacao): quem ativou so acessa a API depois
  de validar o codigo no login, e as rotas marcadas pedem o codigo de novo
- Limite de tentativas por IP e por e-mail (login, redefinicao de senha, cadastro)

## Instalacao no app

```ruby
# config/routes.rb
mount Identity::Engine, at: '/api/v1'

# app/models/user.rb  (colunas: email, password_digest, email_confirmed_at)
class User < ApplicationRecord
  include Identity::Authenticatable
end

# controller base da API
class Api::V1::BaseController < ApplicationController
  include Identity::Authentication
end

# config/initializers/identity.rb  (todas as opcoes: lib/identity.rb)
Identity.configure do |config|
  config.parent_controller = 'Api::V1::BaseController'
  config.parent_mailer = 'ApplicationMailer'
  config.password_reset_url = ->(token) { "https://app.exemplo.com/redefinir-senha?token=#{token}" }
  config.email_confirmation_url = ->(token) { "https://app.exemplo.com/confirmar-email?token=#{token}" }
end
```

Agende `Identity::ExpiredSessionsCleanupJob` (ex.: diario).

### Hash e criptografia

| Dado | Como fica no banco |
|---|---|
| Senha, codigos de recuperacao do 2FA | Argon2id (`Identity::PasswordHasher`), so conferidos |
| E-mail | cifrado, deterministico (permite `find_by(email:)` e indice unico) |
| Segredo TOTP, IP e user agent da sessao | cifrados (Active Record Encryption, AES-256-GCM) |
| Token de sessao | SHA-256: aleatorio de ~234 bits e buscado por igualdade, entao Argon2 nao agrega |

O app precisa das chaves do Active Record Encryption (`bin/rails db:encryption:init`).

Custos do Argon2 em `Identity.argon2_options` (padrao: RFC 9106 low memory,
64 MiB). Aumentar os custos nao invalida senhas: o hash e refeito no proximo
login. Nos testes use custos minimos (`{ t_cost: 1, m_cost: 3, p_cost: 1 }`).
O `has_secure_password` do Rails (fixo em BCrypt) foi substituido por
`Identity::SecurePassword`, com a mesma interface (`authenticate`,
`authenticate_by`, `password_challenge`, `password_reset_token`).

### Contrato com o controller pai

Os controllers da engine herdam de `Identity.parent_controller`, que precisa:

- incluir `Identity::Authentication`;
- responder `render_resource(obj, serializer:, status:, params:)`,
  `render_collection(scope, serializer:, params:)` e
  `render_problem(status, detail:, errors:, **extensions)`;
- converter `ActiveRecord::RecordInvalid` (422), `RecordNotFound` (404) e
  `ActionController::ParameterMissing` (400) em resposta.

A engine nao usa Pundit (desliga `verify_authorized` nos proprios controllers):
cada action ja limita os dados ao usuario logado.

## Uso nos controllers do app

```ruby
class Api::V1::PaymentsController < Api::V1::BaseController
  allow_unauthenticated_access only: :index   # sem token
  require_confirmed_email only: :create        # 403 code=email_not_confirmed
  require_two_factor only: %i[create destroy]  # 403 code=two_factor_required
end
```

**2FA no login:** para quem ativou o 2FA, o `POST /sessions` devolve
`two_factor_required: true` e uma sessao pendente. Ela responde 403
`code=two_factor_required` em tudo ate o `POST /two_factor_verification`; antes
disso so pode sair (`DELETE /sessions/current`). Actions do app que precisem
funcionar com a sessao pendente usam `allow_pending_two_factor`.

`require_two_factor` (acoes sensiveis): quem nao ativou 2FA passa direto. Quem
ativou precisa ter validado um codigo nesta sessao ha menos de
`Identity.two_factor_verification_ttl` (15 min). Ao receber `two_factor_required`,
o cliente pede o codigo, valida e repete a requisicao.

**Limite por e-mail:** `rate_limit ..., by: email_rate_limit_key(:session)` conta
as tentativas pelo SHA-256 do e-mail enviado (ataques de varios IPs contra uma
conta). Use o mesmo no cadastro do app.

`Identity::Current.session` / `Identity::Current.user`: sessao e usuario da requisicao.

## Endpoints (relativos ao ponto de montagem)

| Endpoint | Auth | |
|---|---|---|
| `POST /sessions` | nao | login `{session: {email, password}}`; devolve `token` (unica vez) e `two_factor_required` |
| `GET /sessions` | sim | sessoes ativas (paginado) |
| `DELETE /sessions/current` | sim (pendente ok) | logout |
| `DELETE /sessions/:id` | sim | revoga outra sessao |
| `PATCH /password` | sim + 2FA | `{password: {password_challenge, password}}`; encerra as outras sessoes |
| `POST /password_reset` | nao | `{password_reset: {email}}`; sempre 202 |
| `PATCH /password_reset` | nao | `{password_reset: {token, password}}`; encerra todas as sessoes |
| `POST /email_confirmation` | sim | reenvia o e-mail de confirmacao |
| `PATCH /email_confirmation` | nao | `{email_confirmation: {token}}` |
| `POST /two_factor` | sim | gera segredo + `provisioning_uri` (QR code) |
| `PATCH /two_factor` | sim | `{two_factor: {code}}`; ativa e devolve `recovery_codes` (unica vez) |
| `DELETE /two_factor` | sim + 2FA | desativa |
| `POST /two_factor_verification` | sim (pendente ok) | `{two_factor_verification: {code}}` ou `{recovery_code}`; conclui o login |

`user.send_account_exists_notice` manda ao dono do e-mail o aviso "voce ja tem
conta" com o link de redefinir a senha (usado pelo cadastro do app para nao
revelar quem tem conta).

Os tokens de e-mail chegam ao front pela URL configurada; o front os envia
para a API. Senha trocada invalida o token de redefinicao; e-mail trocado
invalida o de confirmacao (e reenvia o e-mail).

## Testes

Os specs ficam em `engines/identity/spec` e hoje rodam com o app
(`bin/rspec` no app, usando o `rails_helper` dele). Factories:
`:identity_session`, `:identity_otp_credential`. Helpers (`spec/support`):
`auth_headers(user, two_factor_verified:)`, `enable_two_factor(user)`, `totp_code(user)`.

## Para extrair como gem

1. Mover `engines/identity` para um repositorio proprio e publicar.
2. Criar um app dummy (`spec/dummy`) com um `User`, um controller base que
   cumpra o contrato acima e o `rails_helper` proprio; mover os helpers de
   `spec/support` do app que os specs usam (`json`, shared examples).
3. Trocar o append de migracoes (`lib/identity/engine.rb`) por
   `bin/rails identity:install:migrations` e um generator de instalacao.
   A migracao `RenameSessionsToIdentitySessions` existe so por historico
   deste app: na gem, crie `identity_sessions` direto.
4. Generalizar `AddEmailConfirmedAtToUsers` (hoje assume a tabela `users`).
