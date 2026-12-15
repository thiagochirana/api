# frozen_string_literal: true

module Identity
  # "Esqueci minha senha": envia um link por e-mail e redefine a senha com o
  # token do link. Todas as sessoes do usuario sao encerradas.
  class PasswordResetsController < ApplicationController
    allow_unauthenticated_access
    rate_limit to: 5, within: 10.minutes, only: :create, name: 'password_reset', with: :too_many_requests
    rate_limit to: 3, within: 1.hour, only: :create, name: 'password_reset_by_email',
               by: email_rate_limit_key(:password_reset), with: :too_many_requests
    rate_limit to: 10, within: 10.minutes, only: :update, name: 'password_reset_update', with: :too_many_requests

    # POST /password_reset  { "password_reset": { "email": "..." } }
    # Responde 202 mesmo se o e-mail nao existir (nao revela quem tem conta).
    def create
      Identity.user_model.find_by(email: params.expect(password_reset: [:email])[:email].to_s)&.send_password_reset

      head :accepted
    end

    # PATCH /password_reset  { "password_reset": { "token": "...", "password": "nova" } }
    def update
      attributes = params.expect(password_reset: %i[token password])
      user = Identity.user_model.find_by_password_reset_token(attributes[:token].to_s)
      return render_invalid(:token) unless user

      # Quem recebeu o link provou ser dono do e-mail.
      user.assign_attributes(password: attributes[:password],
                             email_confirmed_at: user.email_confirmed_at || Time.current)
      user.save!(context: :password_change)

      head :no_content
    end
  end
end
