# frozen_string_literal: true

module Identity
  # Segredo TOTP (app autenticador) de um usuario. Fica pendente ate o
  # usuario provar que configurou o app com um codigo valido (#enable!).
  class OtpCredential < ApplicationRecord
    # Tolera um passo de 30s para tras (relogio do celular atrasado).
    DRIFT_BEHIND = 30
    RECOVERY_CODES = 10

    # Model de usuario configuravel (Identity.user_class).
    belongs_to :user, class_name: Identity.user_class, # rubocop:disable Rails/ReflectionClassName
                      inverse_of: :otp_credential

    encrypts :secret

    attribute :secret, default: -> { ROTP::Base32.random }
    validates :secret, presence: true

    # Codigos de recuperacao: Argon2id (~51 bits de entropia cada; SHA-256
    # seria quebravel offline se o banco vazasse).
    def self.digest(code)
      Identity::PasswordHasher.create(normalize_code(code))
    end

    def self.normalize_code(code)
      code.to_s.gsub(/[^a-z0-9]/i, '').downcase
    end

    def enabled?
      enabled_at.present?
    end

    def provisioning_uri
      totp.provisioning_uri(user.email)
    end

    # Ativa o 2FA e devolve os codigos de recuperacao em claro (unica vez).
    def enable!
      codes = Array.new(RECOVERY_CODES) { SecureRandom.alphanumeric(10).downcase.scan(/.{5}/).join('-') }
      update!(enabled_at: Time.current, recovery_code_digests: codes.map { self.class.digest(it) })
      codes
    end

    # Codigo do app autenticador ou um codigo de recuperacao (uso unico).
    def verify(code: nil, recovery_code: nil)
      with_lock do
        if code.present?
          verify_totp(code)
        elsif recovery_code.present?
          consume_recovery_code(recovery_code)
        else
          false
        end
      end
    end

    private

    def totp
      ROTP::TOTP.new(secret, issuer: Identity.two_factor_issuer)
    end

    # Cada codigo vale uma vez: `after` rejeita o que ja foi usado (replay).
    def verify_totp(code)
      timestamp = totp.verify(code.to_s.delete(' '), drift_behind: DRIFT_BEHIND, after: last_used_at&.to_i)
      return false unless timestamp

      update!(last_used_at: Time.zone.at(timestamp))
    end

    # Argon2 usa salt aleatorio: confere contra cada hash (no maximo RECOVERY_CODES).
    def consume_recovery_code(code)
      normalized = self.class.normalize_code(code)
      digest = recovery_code_digests.find { Identity::PasswordHasher.verify(normalized, it) }
      return false unless digest

      update!(recovery_code_digests: recovery_code_digests - [digest])
    end
  end
end
