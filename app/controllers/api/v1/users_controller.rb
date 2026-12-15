# frozen_string_literal: true

module Api
  module V1
    class UsersController < BaseController
      allow_unauthenticated_access only: :create
      rate_limit to: 10, within: 10.minutes, only: :create, name: 'signup',
                 with: -> { render_problem(:too_many_requests) }
      rate_limit to: 3, within: 1.hour, only: :create, name: 'signup_by_email', by: email_rate_limit_key(:user),
                 with: -> { render_problem(:too_many_requests) }

      # POST /api/v1/users  { "user": { "name", "email", "password" } }
      #
      # Responde 202 sem corpo, tenha ou nao conta com o e-mail (nao revela
      # quem e cliente). Conta nova recebe o e-mail de confirmacao; e-mail ja
      # cadastrado recebe um aviso com o link de redefinir a senha. Depois de
      # confirmar, o usuario entra com POST /api/v1/sessions.
      def create
        user = User.new(user_params)
        authorize user

        register(user)
        head :accepted
      end

      private

      def user_params
        params.expect(user: %i[name email password])
      end

      # Erros de validacao (nome, senha, formato do e-mail) voltam em 422;
      # "e-mail ja usado" nunca.
      def register(user)
        user.validate
        taken = user.errors.delete(:email, :taken).present?
        raise ActiveRecord::RecordInvalid, user if user.errors.any?
        return notify_existing(user.email) if taken

        save_new(user)
      end

      # Cadastro simultaneo com o mesmo e-mail: o segundo cai aqui.
      def save_new(user)
        user.save!
      rescue ActiveRecord::RecordNotUnique
        notify_existing(user.email)
      rescue ActiveRecord::RecordInvalid
        raise unless user.errors.of_kind?(:email, :taken)

        notify_existing(user.email)
      end

      def notify_existing(email)
        User.find_by(email:)&.send_account_exists_notice
      end
    end
  end
end
