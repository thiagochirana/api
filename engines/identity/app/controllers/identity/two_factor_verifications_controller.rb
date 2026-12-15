# frozen_string_literal: true

module Identity
  # Valida um codigo 2FA na sessao atual: conclui o login de quem tem 2FA
  # (sessao pendente) e libera por um tempo as rotas com require_two_factor.
  class TwoFactorVerificationsController < ApplicationController
    allow_pending_two_factor
    rate_limit to: 5, within: 5.minutes, name: 'two_factor_verification', with: :too_many_requests,
               by: -> { Current.user&.id || request.remote_ip }

    # POST /two_factor_verification
    #   { "two_factor_verification": { "code": "123456" } }
    #   { "two_factor_verification": { "recovery_code": "abcde-12345" } }
    def create
      credential = Current.user.otp_credential
      unless credential&.enabled?
        return render_problem(:conflict, detail: I18n.t('identity.errors.two_factor_not_enabled'))
      end

      attributes = params.expect(two_factor_verification: %i[code recovery_code])
      return render_invalid(:code) unless credential.verify(**attributes.to_h.symbolize_keys)

      Current.session.two_factor_verified!
      render_resource Current.session, serializer: SessionSerializer, params: { current_session: Current.session }
    end
  end
end
