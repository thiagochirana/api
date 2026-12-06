# frozen_string_literal: true

module Identity
  # Substitui o `has_secure_password` do Rails (fixo em BCrypt) por Argon2id,
  # mantendo a mesma interface, para o resto do codigo nao mudar:
  #
  #   user.password = 'segredo'                 # grava password_digest (Argon2id)
  #   user.authenticate('segredo')              # => user ou false
  #   User.authenticate_by(email:, password:)   # tempo constante (Active Record)
  #   user.update(password: 'nova', password_challenge: 'atual')
  #   user.password_reset_token / User.find_by_password_reset_token(token)
  #
  # Coluna necessaria: password_digest (string).
  module SecurePassword
    extend ActiveSupport::Concern

    MAX_LENGTH = 128

    included do
      attr_reader :password
      attr_accessor :password_confirmation, :password_challenge

      validate :password_digest_present
      validates :password, length: { maximum: MAX_LENGTH }, allow_nil: true
      validates :password, confirmation: true, allow_blank: true
      validate :password_challenge_matches

      # O token deixa de valer assim que a senha muda (o salt muda junto).
      generates_token_for(:password_reset, expires_in: Identity.password_reset_ttl) { password_salt&.last(10) }
    end

    class_methods do
      def find_by_password_reset_token(token)
        find_by_token_for(:password_reset, token)
      end

      def find_by_password_reset_token!(token)
        find_by_token_for!(:password_reset, token)
      end
    end

    # nil apaga a senha; string vazia e ignorada (mesmo comportamento do Rails).
    def password=(unencrypted)
      if unencrypted.nil?
        @password = nil
        self.password_digest = nil
      elsif !unencrypted.empty?
        @password = unencrypted
        self.password_digest = Identity::PasswordHasher.create(unencrypted)
      end
    end

    def authenticate_password(unencrypted)
      return false unless Identity::PasswordHasher.verify(unencrypted, password_digest)

      rehash_password(unencrypted)
      self
    end
    alias authenticate authenticate_password

    def password_reset_token
      generate_token_for(:password_reset)
    end

    # Salt do hash Argon2 ($argon2id$v=19$m=...,t=...,p=...$<salt>$<hash>).
    def password_salt
      password_digest&.split('$')&.fetch(4, nil)
    end

    private

    def password_digest_present
      errors.add(:password, :blank) if password_digest.blank?
    end

    # Confere a senha atual contra o hash ANTERIOR a esta alteracao.
    def password_challenge_matches
      return if password_challenge.nil?

      digest_was = attribute_in_database(:password_digest)
      errors.add(:password_challenge) unless Identity::PasswordHasher.verify(password_challenge, digest_was)
    end

    # Custos do Argon2 aumentaram: refaz o hash agora que temos a senha em claro.
    # update_column: nao dispara callbacks (trocar o hash nao e trocar a senha,
    # entao as outras sessoes nao podem ser derrubadas).
    def rehash_password(unencrypted)
      return unless persisted? && Identity::PasswordHasher.needs_rehash?(password_digest)

      update_column(:password_digest, Identity::PasswordHasher.create(unencrypted)) # rubocop:disable Rails/SkipsModelValidations
    end
  end
end
