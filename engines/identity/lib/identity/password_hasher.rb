# frozen_string_literal: true

require 'argon2'

module Identity
  # Hash Argon2id (RFC 9106) para tudo que so precisa ser CONFERIDO, nunca lido
  # de volta: senhas e codigos de recuperacao do 2FA.
  #
  # Nao use para dados que o sistema precisa ler (CPF, dados do pagador...):
  # para isso, `encrypts` (Active Record Encryption, AES-256-GCM).
  #
  # Custos em Identity.argon2_options. O hash gravado carrega os parametros
  # usados ($argon2id$v=19$m=65536,t=3,p=4$salt$hash); se os custos mudarem,
  # o hash e refeito no proximo login (ver #needs_rehash?).
  module PasswordHasher
    module_function

    def create(secret)
      Argon2::Password.create(secret.to_s, **Identity.argon2_options)
    end

    # Tempo constante; hash ausente ou invalido (ex.: legado BCrypt) => false.
    def verify(secret, digest)
      return false if secret.nil? || digest.blank?

      Argon2::Password.verify_password(secret.to_s, digest)
    rescue Argon2::ArgonHashFail
      false
    end

    def needs_rehash?(digest)
      digest.present? && !digest.start_with?(current_prefix)
    end

    def current_prefix
      options = Identity.argon2_options
      "$argon2id$v=19$m=#{2**options.fetch(:m_cost)},t=#{options.fetch(:t_cost)},p=#{options.fetch(:p_cost)}$"
    end
  end
end
