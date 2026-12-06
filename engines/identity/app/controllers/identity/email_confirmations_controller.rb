# frozen_string_literal: true

module Identity
  class EmailConfirmationsController < ApplicationController
    allow_unauthenticated_access only: :update
    rate_limit to: 3, within: 10.minutes, only: :create, name: 'email_confirmation', with: :too_many_requests

    # POST /email_confirmation  reenvia o e-mail de confirmacao
    def create
      if Current.user.email_confirmed?
        return render_problem(:conflict, detail: I18n.t('identity.errors.email_already_confirmed'))
      end

      Current.user.send_email_confirmation
      head :accepted
    end

    # PATCH /email_confirmation  { "email_confirmation": { "token": "..." } }
    def update
      token = params.expect(email_confirmation: [:token])[:token].to_s
      user = Identity.user_model.find_by_token_for(:email_confirmation, token)
      return render_invalid(:token) unless user

      user.confirm_email!
      head :no_content
    end
  end
end
