# frozen_string_literal: true

module Identity
  # provisioning_uri vira o QR code lido pelo app autenticador; secret e a
  # alternativa para digitar manualmente.
  class TwoFactorSetupSerializer
    include Alba::Resource

    attributes :secret, :provisioning_uri
  end
end
