# frozen_string_literal: true

module BrasilPagamentosHelpers
  MERCADO_PAGO_URL = 'https://api.mercadopago.com'
  MERCADO_PAGO_TOKEN = 'TEST-ACCESS-TOKEN'
  MERCADO_PAGO_WEBHOOK_SECRET = 'webhook-secret'

  # Order no formato da API de Orders do Mercado Pago.
  def mercado_pago_order(id: 'ORD01TEST', status: 'processed', status_detail: 'accredited', reference: 'ref-1',
                         amount: '100.00', payment_method: { 'id' => 'master', 'type' => 'credit_card' })
    {
      'id' => id, 'type' => 'online', 'status' => status, 'status_detail' => status_detail,
      'external_reference' => reference, 'total_amount' => amount,
      'transactions' => { 'payments' => [{ 'id' => 'PAY01TEST', 'amount' => amount, 'status' => status,
                                           'status_detail' => status_detail, 'payment_method' => payment_method }] }
    }
  end

  def mercado_pago_pix_order(**)
    mercado_pago_order(status: 'action_required', status_detail: 'waiting_transfer',
                       payment_method: { 'id' => 'pix', 'type' => 'bank_transfer', 'qr_code' => '00020126pix',
                                         'qr_code_base64' => 'iVBORw0KGgo=', 'ticket_url' => 'https://mp.test/ticket' },
                       **)
  end

  def stub_mercado_pago(method, path, body:, status: 200)
    stub_request(method, "#{MERCADO_PAGO_URL}#{path}")
      .to_return(status:, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  # Headers de um webhook assinado como o Mercado Pago assina.
  def mercado_pago_webhook_headers(data_id:, request_id: SecureRandom.uuid, timestamp: (Time.current.to_f * 1000).to_i,
                                   secret: MERCADO_PAGO_WEBHOOK_SECRET)
    manifest = "id:#{data_id.downcase};request-id:#{request_id};ts:#{timestamp};"
    signature = OpenSSL::HMAC.hexdigest('SHA256', secret, manifest)
    { 'x-signature' => "ts=#{timestamp},v1=#{signature}", 'x-request-id' => request_id,
      'Content-Type' => 'application/json' }
  end

  STRIPE_URL = 'https://api.stripe.com'
  STRIPE_WEBHOOK_SECRET = 'whsec_test'
  EFI_PIX_URL = 'https://pix-h.api.efipay.com.br'
  EFI_CHARGES_URL = 'https://cobrancas-h.api.efipay.com.br'
  EFI_WEBHOOK_SECRET = 'efi-hmac'

  # Certificado autoassinado (PEM em base64), como viria de ENV.
  def self.efi_certificate
    @efi_certificate ||= begin
      key = OpenSSL::PKey::RSA.new(2048)
      cert = self_signed(key)
      Base64.strict_encode64(cert.to_pem + key.to_pem)
    end
  end

  def self.self_signed(key)
    name = OpenSSL::X509::Name.parse('/CN=efi-test')
    cert = OpenSSL::X509::Certificate.new
    cert.version = 2
    cert.subject = cert.issuer = name
    cert.public_key = key.public_key
    cert.not_before = Time.current
    cert.not_after = 1.hour.from_now
    cert.sign(key, OpenSSL::Digest.new('SHA256'))
  end

  def stub_json(method, url, body:, status: 200)
    stub_request(method, url).to_return(status:, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  def stub_efi_tokens
    stub_json(:post, "#{EFI_PIX_URL}/oauth/token", body: { access_token: 'pix-token', expires_in: 3600 })
    stub_json(:post, "#{EFI_CHARGES_URL}/v1/authorize", body: { access_token: 'charges-token', expires_in: 600 })
  end

  def stripe_intent(id: 'pi_1', status: 'succeeded', reference: 'ref-1', **attributes)
    { 'id' => id, 'object' => 'payment_intent', 'status' => status, 'amount' => 10_000,
      'client_secret' => "#{id}_secret_x", 'metadata' => { 'reference' => reference },
      'latest_charge' => { 'id' => 'ch_1', 'refunded' => false, 'amount_refunded' => 0, 'disputed' => false } }
      .merge(attributes.stringify_keys)
  end

  def stripe_webhook_headers(body, timestamp: Time.now.to_i, secret: STRIPE_WEBHOOK_SECRET)
    signature = OpenSSL::HMAC.hexdigest('SHA256', secret, "#{timestamp}.#{body}")
    { 'Stripe-Signature' => "t=#{timestamp},v1=#{signature}", 'Content-Type' => 'application/json' }
  end
end

RSpec.configure do |config|
  config.include BrasilPagamentosHelpers

  config.around do |example|
    original = BrasilPagamentos.gateways.dup
    original_fallbacks = BrasilPagamentos.fallbacks.dup
    BrasilPagamentos::TokenCache.clear
    BrasilPagamentos.gateways.merge!(
      mercado_pago: { access_token: BrasilPagamentosHelpers::MERCADO_PAGO_TOKEN,
                      webhook_secret: BrasilPagamentosHelpers::MERCADO_PAGO_WEBHOOK_SECRET },
      stripe: { secret_key: 'sk_test_1', webhook_secret: BrasilPagamentosHelpers::STRIPE_WEBHOOK_SECRET },
      efi: { client_id: 'efi-id', client_secret: 'efi-secret', sandbox: true, pix_key: 'chave@example.com',
             certificate: BrasilPagamentosHelpers.efi_certificate, webhook_url: 'https://api.example.com/payments/webhooks/efi',
             webhook_secret: BrasilPagamentosHelpers::EFI_WEBHOOK_SECRET, allowed_ips: [] }
    )
    example.run
  ensure
    BrasilPagamentos.gateways.replace(original)
    BrasilPagamentos.fallbacks.replace(original_fallbacks)
  end
end
