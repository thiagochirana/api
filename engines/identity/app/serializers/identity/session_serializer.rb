# frozen_string_literal: true

module Identity
  class SessionSerializer
    include Alba::Resource

    attributes :id, :ip_address, :user_agent, :last_used_at, :expires_at, :two_factor_verified_at, :created_at

    # params[:current_session]: marca a sessao usada nesta requisicao.
    attribute :current do |session|
      session.id == params[:current_session]&.id
    end
  end
end
