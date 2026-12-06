# frozen_string_literal: true

module Identity
  # Ativacao do 2FA (TOTP):
  #   1. POST   /two_factor  gera o segredo (QR code no app do usuario)
  #   2. PATCH  /two_factor  confirma com um codigo e ativa; devolve os codigos de recuperacao
  #   3. DELETE /two_factor  desativa (exige 2FA validado ha pouco)
  class TwoFactorController < ApplicationController
    require_two_factor only: :destroy
    rate_limit to: 10, within: 10.minutes, only: :update, name: 'two_factor_enable', with: :too_many_requests

    # POST /two_factor
    def create
      return render_already_enabled if Current.user.two_factor_enabled?

      OtpCredential.where(user: Current.user).delete_all
      credential = OtpCredential.create!(user: Current.user)

      render_resource credential, serializer: TwoFactorSetupSerializer, status: :created
    end

    # PATCH /two_factor  { "two_factor": { "code": "123456" } }
    def update
      credential = OtpCredential.find_by!(user: Current.user)
      return render_already_enabled if credential.enabled?
      return render_invalid(:code) unless credential.verify(code: params.expect(two_factor: [:code])[:code])

      recovery_codes = credential.enable!
      Current.session.two_factor_verified!

      render_resource credential, serializer: TwoFactorSerializer, params: { recovery_codes: }
    end

    # DELETE /two_factor
    def destroy
      OtpCredential.where(user: Current.user).delete_all
      head :no_content
    end

    private

    def render_already_enabled
      render_problem(:conflict, detail: I18n.t('identity.errors.two_factor_already_enabled'))
    end
  end
end
