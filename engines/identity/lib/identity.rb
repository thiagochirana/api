# frozen_string_literal: true

require 'rails'
require 'alba'
require 'rotp'
require 'identity/version'
require 'identity/password_hasher'
require 'identity/engine'

# Autenticacao de API: sessoes por token opaco, confirmacao de e-mail,
# recuperacao/troca de senha e 2FA (TOTP) exigido por rota.
#
# Configure em config/initializers/identity.rb do app (ver README da engine).
module Identity
  # --- Integracao com o app ---------------------------------------------------
  # Model de usuario (precisa incluir Identity::Authenticatable).
  mattr_accessor :user_class, default: 'User'
  # Serializer (Alba) do usuario, usado na resposta do login.
  mattr_accessor :user_serializer, default: 'UserSerializer'
  # Controller base dos endpoints da engine. Precisa incluir
  # Identity::Authentication e responder render_resource, render_collection
  # e render_problem (ver README da engine).
  mattr_accessor :parent_controller, default: 'ApplicationController'
  # Mailer base (define remetente e layout).
  mattr_accessor :parent_mailer, default: 'ActionMailer::Base'
  # Fila dos jobs da engine (os e-mails usam a fila do Action Mailer).
  mattr_accessor :queue, default: :default

  # --- Links enviados por e-mail ----------------------------------------------
  # Recebem o token e devolvem a URL da tela do front (web/app) que conclui o
  # fluxo chamando a API. Ex.: ->(token) { "https://app.exemplo.com/senha?token=#{token}" }
  mattr_accessor :password_reset_url
  mattr_accessor :email_confirmation_url

  # --- Prazos ------------------------------------------------------------------
  # Prazo maximo da sessao, mesmo em uso.
  mattr_accessor :session_ttl, default: 30.days
  # Sessao parada (sem requisicoes) por mais que isso expira antes. nil desliga.
  mattr_accessor :session_idle_timeout, default: 7.days
  mattr_accessor :password_reset_ttl, default: 15.minutes
  mattr_accessor :email_confirmation_ttl, default: 2.days
  # Por quanto tempo um codigo 2FA validado libera as rotas com require_two_factor.
  mattr_accessor :two_factor_verification_ttl, default: 15.minutes

  # --- Hash de senhas (Argon2id) ---------------------------------------------
  # Custos do Argon2 (m_cost e expoente: 16 => 2^16 KiB = 64 MiB por hash).
  # Padrao: perfil RFC 9106 "low memory". Ao aumentar, os hashes antigos sao
  # refeitos no proximo login. Em teste, use custos minimos (ver initializer).
  mattr_accessor :argon2_options, default: Argon2::Profiles::RFC_9106_LOW_MEMORY.dup

  # --- 2FA ---------------------------------------------------------------------
  # Nome exibido no app autenticador (Google Authenticator, 1Password...).
  mattr_accessor :two_factor_issuer, default: 'App'

  def self.configure
    yield self
  end

  def self.user_model
    user_class.constantize
  end
end
