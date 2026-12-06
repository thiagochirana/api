# frozen_string_literal: true

module Identity
  # Troca de senha do usuario logado. As outras sessoes sao encerradas.
  class PasswordsController < ApplicationController
    require_two_factor
    rate_limit to: 10, within: 10.minutes, name: 'password_change', with: :too_many_requests

    # PATCH /password  { "password": { "password_challenge": "atual", "password": "nova" } }
    def update
      user = Current.user
      # to_s: password_challenge nil faria o Rails pular a conferencia da senha atual.
      user.assign_attributes(password: password_params[:password],
                             password_challenge: password_params[:password_challenge].to_s)
      user.save!(context: :password_change)

      head :no_content
    end

    private

    def password_params
      params.expect(password: %i[password password_challenge])
    end
  end
end
