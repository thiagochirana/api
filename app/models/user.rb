# frozen_string_literal: true

class User < ApplicationRecord
  # E-mail, senha, sessoes, confirmacao de e-mail e 2FA (engine Identity).
  include Identity::Authenticatable

  # Dado pessoal: cifrado em repouso (o e-mail e cifrado pela engine Identity).
  encrypts :name

  normalizes :name, with: ->(name) { name.squish }

  validates :name, presence: true, length: { maximum: 120 }
end
