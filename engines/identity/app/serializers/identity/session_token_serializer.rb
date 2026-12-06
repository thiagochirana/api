# frozen_string_literal: true

module Identity
  # Resposta do login: unico momento em que o token aparece em claro.
  class SessionTokenSerializer
    include Alba::Resource

    attributes :token, :expires_at

    attribute :user do |session|
      Identity.user_serializer.constantize.new(session.user).serializable_hash
    end
  end
end
