# frozen_string_literal: true

# Engine de pagamentos (engines/brasil_pagamentos). Opcoes em engines/brasil_pagamentos/README.md.
BrasilPagamentos.configure do |config|
  config.default_gateway = :mercado_pago
  config.queue = :critical

  # Ordem de tentativa quando um gateway falha (so entram os configurados;
  # os nao configurados sao pulados). Ex.: PAYMENTS_PIX_FALLBACKS=mercado_pago,efi
  config.fallbacks = {
    pix: ENV.fetch('PAYMENTS_PIX_FALLBACKS', 'mercado_pago').split(',').map(&:strip),
    card: ENV.fetch('PAYMENTS_CARD_FALLBACKS', 'mercado_pago').split(',').map(&:strip)
  }

  # Integracoes > (aplicacao) > Credenciais / Webhooks.
  # Webhook: evento "Order (Mercado Pago)" -> https://<api>/payments/webhooks/mercado_pago
  config.gateways[:mercado_pago] = {
    access_token: ENV.fetch('MERCADO_PAGO_ACCESS_TOKEN', nil),
    webhook_secret: ENV.fetch('MERCADO_PAGO_WEBHOOK_SECRET', nil)
  }

  # Dashboard > Developers. Webhook -> https://<api>/payments/webhooks/stripe
  # (eventos payment_intent.* e charge.refunded / charge.dispute.*)
  config.gateways[:stripe] = {
    secret_key: ENV.fetch('STRIPE_SECRET_KEY', nil),
    webhook_secret: ENV.fetch('STRIPE_WEBHOOK_SECRET', nil)
  }

  # Efi: Pix exige certificado (.p12 em base64 ou caminho). Webhook do Pix:
  #   bin/rails runner 'BrasilPagamentos.gateway(:efi).register_pix_webhook!'
  config.gateways[:efi] = {
    client_id: ENV.fetch('EFI_CLIENT_ID', nil),
    client_secret: ENV.fetch('EFI_CLIENT_SECRET', nil),
    sandbox: ENV.fetch('EFI_SANDBOX', Rails.env.production? ? 'false' : 'true') == 'true',
    pix_key: ENV.fetch('EFI_PIX_KEY', nil),
    certificate: ENV.fetch('EFI_CERTIFICATE', nil),
    certificate_password: ENV.fetch('EFI_CERTIFICATE_PASSWORD', nil),
    webhook_url: ENV.fetch('EFI_WEBHOOK_URL', nil),
    webhook_secret: ENV.fetch('EFI_WEBHOOK_SECRET', nil)
  }
end
