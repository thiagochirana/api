# frozen_string_literal: true

module Identity
  # Uma sessao = um token de acesso emitido para um dispositivo.
  # Guardamos so o SHA-256 do token; o valor em claro existe apenas em
  # memoria (#token) logo apos a criacao.
  #
  # Por que SHA-256 e nao Argon2 no token: ele e aleatorio (~234 bits), entao
  # forca bruta e inviavel mesmo com hash rapido; e a busca e por igualdade do
  # digest (indice unico), o que exige hash deterministico (Argon2 tem salt).
  class Session < ApplicationRecord
    LAST_USED_PRECISION = 1.minute

    # Model de usuario configuravel (Identity.user_class).
    belongs_to :user, class_name: Identity.user_class, # rubocop:disable Rails/ReflectionClassName
                      inverse_of: :sessions

    attr_reader :token

    # Dados pessoais (LGPD): cifrados em repouso.
    encrypts :ip_address, :user_agent

    before_validation :generate_token, on: :create
    before_validation :set_expiration, on: :create

    validates :token_digest, presence: true, uniqueness: true
    validates :expires_at, presence: true

    # Ativa: dentro do prazo maximo e usada ha menos de Identity.session_idle_timeout.
    scope :active, -> { where(expires_at: Time.current..).and(recently_used) }
    scope :expired, -> { where(expires_at: ...Time.current).or(where.not(id: recently_used.select(:id))) }

    # Ultimo uso (last_used_at, ou a criacao se nunca foi usada) dentro do prazo de inatividade.
    def self.recently_used
      timeout = Identity.session_idle_timeout
      return all unless timeout

      cutoff = timeout.ago
      where(last_used_at: cutoff..).or(where(last_used_at: nil, created_at: cutoff..))
    end

    def self.authenticate_by_token(token)
      return if token.blank?

      active.find_by(token_digest: digest(token))&.tap(&:track_usage!)
    end

    def self.digest(token)
      OpenSSL::Digest::SHA256.hexdigest(token)
    end

    # Evita um UPDATE a cada request: so grava se passou LAST_USED_PRECISION.
    def track_usage!
      return if last_used_at&.after?(LAST_USED_PRECISION.ago)

      update!(last_used_at: Time.current)
    end

    # Usuario com 2FA ativo que ainda nao validou um codigo nesta sessao:
    # login incompleto, a sessao nao acessa a API.
    def two_factor_pending?
      two_factor_verified_at.nil? && user.two_factor_enabled?
    end

    # 2FA validado nesta sessao ha menos de Identity.two_factor_verification_ttl.
    def two_factor_verified?
      two_factor_verified_at.present? && two_factor_verified_at.after?(Identity.two_factor_verification_ttl.ago)
    end

    def two_factor_verified!
      update!(two_factor_verified_at: Time.current)
    end

    private

    def generate_token
      @token = SecureRandom.base58(40)
      self.token_digest = self.class.digest(@token)
    end

    def set_expiration
      self.expires_at ||= Identity.session_ttl.from_now
    end
  end
end
