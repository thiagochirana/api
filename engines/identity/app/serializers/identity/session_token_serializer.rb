# frozen_string_literal: true

module Identity
  # Resposta do login: unico momento em que o token aparece em claro.
  class SessionTokenSerializer
    include Alba::Resource

    attributes :token, :expires_at

    # true: o usuario tem 2FA; a sessao so acessa a API depois de
    # POST /two_factor_verification com um codigo.
    attribute :two_factor_required, &:two_factor_pending?

    attribute :user do |session|
      Identity.user_serializer.constantize.new(session.user).serializable_hash
    end
  end
end
