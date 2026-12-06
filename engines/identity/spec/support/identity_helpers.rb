# frozen_string_literal: true

module IdentityHelpers
  # Headers de uma requisicao autenticada como `user`.
  # two_factor_verified: sessao que acabou de validar o 2FA.
  def auth_headers(user = create(:user), two_factor_verified: false)
    session = user.sessions.create!(two_factor_verified_at: (Time.current if two_factor_verified))
    { 'Authorization' => "Bearer #{session.token}" }
  end

  # Usuario com 2FA ativo. O codigo atual do app autenticador: totp_code(user).
  def enable_two_factor(user)
    create(:identity_otp_credential, :enabled, user:)
  end

  def totp_code(user, at: Time.current)
    ROTP::TOTP.new(user.reload.otp_credential.secret).at(at)
  end
end

RSpec.configure do |config|
  config.include IdentityHelpers, type: :request
  config.include IdentityHelpers, type: :model
end
