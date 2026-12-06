# frozen_string_literal: true

module Identity
  class TwoFactorSerializer
    include Alba::Resource

    attributes :enabled_at

    # Em claro so na ativacao (params[:recovery_codes]); depois, nunca mais.
    attribute :recovery_codes do
      params[:recovery_codes]
    end
  end
end
