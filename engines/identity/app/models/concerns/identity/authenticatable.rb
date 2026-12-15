# frozen_string_literal: true

module Identity
  # Inclua no model de usuario do app:
  #
  #   class User < ApplicationRecord
  #     include Identity::Authenticatable
  #   end
  #
  # Colunas necessarias: email, password_digest, email_confirmed_at.
  # Requer as chaves do Active Record Encryption (bin/rails db:encryption:init).
  module Authenticatable
    extend ActiveSupport::Concern

    included do
      # Senha com Argon2id (no lugar do has_secure_password/BCrypt). Tambem gera
      # password_reset_token / find_by_password_reset_token.
      include Identity::SecurePassword

      # E-mail cifrado (AES-256-GCM). Deterministico para permitir busca exata
      # (login, unicidade); o banco nunca ve o e-mail em claro.
      encrypts :email, deterministic: true

      has_many :sessions, class_name: 'Identity::Session', dependent: :delete_all, inverse_of: :user
      has_one :otp_credential, class_name: 'Identity::OtpCredential', dependent: :delete, inverse_of: :user

      # O token deixa de valer se o e-mail mudar.
      generates_token_for(:email_confirmation, expires_in: Identity.email_confirmation_ttl) { email }

      normalizes :email, with: ->(email) { email.strip.downcase }

      validates :email, presence: true, length: { maximum: 255 },
                        format: { with: URI::MailTo::EMAIL_REGEXP },
                        uniqueness: true
      validates :password, length: { minimum: 8 }, allow_nil: true
      # Troca de senha (save(context: :password_change)): senha vazia nao passa.
      validates :password, presence: true, on: :password_change

      before_save :reset_email_confirmation, if: -> { will_save_change_to_email? && persisted? }
      after_update :revoke_other_sessions, if: :saved_change_to_password_digest?
      after_commit :send_email_confirmation, on: %i[create update], if: :email_confirmation_pending?
    end

    def email_confirmed?
      email_confirmed_at.present?
    end

    def confirm_email!
      update!(email_confirmed_at: Time.current) unless email_confirmed?
    end

    def two_factor_enabled?
      otp_credential&.enabled? || false
    end

    def send_email_confirmation
      Identity::Mailer.with(user: self, locale: I18n.locale.to_s).email_confirmation.deliver_later
    end

    def send_account_exists_notice
      Identity::Mailer.with(user: self, locale: I18n.locale.to_s).account_exists.deliver_later
    end

    def send_password_reset
      Identity::Mailer.with(user: self, locale: I18n.locale.to_s).password_reset.deliver_later
    end

    private

    def reset_email_confirmation
      self.email_confirmed_at = nil
    end

    def email_confirmation_pending?
      saved_change_to_email? && !email_confirmed?
    end

    # Senha mudou: derruba todas as sessoes, menos a da requisicao atual
    # (quem trocou a senha continua logado).
    def revoke_other_sessions
      sessions.where.not(id: Identity::Current.session&.id).delete_all
    end
  end
end
