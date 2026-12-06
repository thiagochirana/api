# frozen_string_literal: true

# Engine de autenticacao (engines/identity). Opcoes em engines/identity/lib/identity.rb.
Identity.configure do |config|
  config.parent_controller = 'Api::V1::BaseController'
  config.parent_mailer = 'ApplicationMailer'
  config.queue = :low
  # Argon2 com custo minimo nos testes (o padrao usa 64 MiB e ~100 ms por hash).
  config.argon2_options = { t_cost: 1, m_cost: 3, p_cost: 1 } if Rails.env.test?
  config.two_factor_issuer = ENV.fetch('APP_NAME', 'Eupresa')

  # Telas do front que recebem o token do e-mail e chamam a API.
  # No app mobile, use universal links / app links para essas URLs.
  frontend_url = ENV.fetch('FRONTEND_URL', 'http://localhost:3001')
  config.password_reset_url = ->(token) { "#{frontend_url}/redefinir-senha?#{{ token: }.to_query}" }
  config.email_confirmation_url = ->(token) { "#{frontend_url}/confirmar-email?#{{ token: }.to_query}" }
end
