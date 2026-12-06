# frozen_string_literal: true

module BrasilPagamentos
  # Dados do pagador (e-mail, nome, CPF/CNPJ) e tudo que vem do gateway ficam
  # cifrados em repouso (Active Record Encryption, AES-256-GCM).
  #
  # Colunas text com JSON cifrado: leia pelo model; consultas SQL nesses campos
  # nao funcionam. Dados de cartao nunca chegam aqui: o front gera um token no
  # gateway e so o token (de uso unico) passa pela engine.
  module Payment::Encryption
    extend ActiveSupport::Concern

    included do
      serialize :payer, coder: JSON, type: Hash
      serialize :metadata, coder: JSON, type: Hash
      serialize :gateway_response, coder: JSON
      serialize :next_action, coder: JSON
      serialize :attempts, coder: JSON, type: Array

      encrypts :payer, :metadata, :gateway_response, :next_action, :attempts
    end
  end
end
