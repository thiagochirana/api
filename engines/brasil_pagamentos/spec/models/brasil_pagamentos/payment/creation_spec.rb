# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BrasilPagamentos::Payment::Creation do
  let(:payer) { { email: 'a@example.com' } }
  let(:mp_orders) { "#{BrasilPagamentosHelpers::MERCADO_PAGO_URL}/v1/orders" }
  let(:stripe_intents) { "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents" }

  describe 'Pix' do
    before { BrasilPagamentos.fallbacks[:pix] = %i[mercado_pago stripe] }

    def stripe_pix
      stripe_intent(status: 'requires_action', latest_charge: nil,
                    next_action: { 'pix_display_qr_code' => { 'data' => '000201stripe' } })
    end

    it 'usa o primeiro gateway quando funciona' do
      stub_mercado_pago(:post, '/v1/orders', body: mercado_pago_pix_order)

      expect(BrasilPagamentos.pix(amount: 10, payer:)).to have_attributes(gateway: 'mercado_pago', attempts: [])
    end

    it 'passa para o proximo em falha temporaria, mesmo ambigua (timeout de leitura)' do
      stub_request(:post, mp_orders).to_raise(Net::ReadTimeout)
      stub_json(:post, stripe_intents, body: stripe_pix)

      payment = BrasilPagamentos.pix(amount: 10, payer:)

      expect(payment).to have_attributes(gateway: 'stripe', external_id: 'pi_1', pix_qr_code: '000201stripe')
      expect(payment.attempts).to contain_exactly(include('gateway' => 'mercado_pago', 'error' => 'BrasilPagamentos::GatewayError'))
    end

    it 'gera nova chave de idempotencia no proximo gateway' do
      stub_mercado_pago(:post, '/v1/orders', status: 500, body: {})
      stub_json(:post, stripe_intents, body: stripe_pix)

      payment = BrasilPagamentos.pix(amount: 10, payer:)

      first_key = WebMock::RequestRegistry.instance.requested_signatures.hash.keys
                                          .find { it.uri.host == 'api.mercadopago.com' }.headers['X-Idempotency-Key']
      expect(payment.idempotency_key).not_to eq(first_key)
    end

    it 'pula gateway nao configurado' do
      BrasilPagamentos.gateways[:mercado_pago] = {}
      stub_json(:post, stripe_intents, body: stripe_pix)

      expect(BrasilPagamentos.pix(amount: 10, payer:).gateway).to eq('stripe')
    end

    it 'nao passa adiante quando o pedido e recusado (4xx)' do
      stub_mercado_pago(:post, '/v1/orders', status: 400, body: { errors: [{ code: 'invalid_payer' }] })

      expect { BrasilPagamentos.pix(amount: 10, payer:) }.to raise_error(BrasilPagamentos::GatewayError)
      expect(BrasilPagamentos::Payment.sole).to have_attributes(gateway: 'mercado_pago', status: 'failed')
      expect(a_request(:post, stripe_intents)).not_to have_been_made
    end

    it 'levanta a ultima falha quando todos falham, deixando o pagamento pendente' do
      stub_request(:post, mp_orders).to_timeout
      stub_request(:post, stripe_intents).to_timeout

      expect { BrasilPagamentos.pix(amount: 10, payer:) }.to raise_error(BrasilPagamentos::GatewayError)
      expect(BrasilPagamentos::Payment.sole).to have_attributes(gateway: 'stripe', status: 'pending')
      expect(BrasilPagamentos::Payment.sole.attempts.size).to eq(2)
    end

    it 'gateway informado desliga o fallback' do
      stub_request(:post, mp_orders).to_timeout

      expect { BrasilPagamentos.pix(amount: 10, payer:, gateway: :mercado_pago) }.to raise_error(BrasilPagamentos::GatewayError)
      expect(a_request(:post, stripe_intents)).not_to have_been_made
    end
  end

  describe 'cartao' do
    before { BrasilPagamentos.fallbacks[:card] = %i[mercado_pago stripe] }

    let(:tokens) { { mercado_pago: 'mp-token', stripe: 'pm_card' } }

    def pay(token: tokens, installments: 1)
      BrasilPagamentos.card(amount: 50, token:, payment_method_id: 'master', installments:, payer:)
    end

    it 'passa adiante so se o pedido com certeza nao foi processado, com o token do proximo gateway' do
      stub_request(:post, mp_orders).to_raise(Errno::ECONNREFUSED)
      stub_json(:post, stripe_intents, body: stripe_intent)

      expect(pay).to have_attributes(gateway: 'stripe', status: 'approved')
      expect(a_request(:post,
                       stripe_intents).with(body: hash_including('payment_method' => 'pm_card'))).to have_been_made
    end

    it 'nao passa adiante em timeout de leitura (poderia cobrar duas vezes)' do
      stub_request(:post, mp_orders).to_raise(Net::ReadTimeout)

      expect { pay }.to raise_error(BrasilPagamentos::GatewayError)
      expect(a_request(:post, stripe_intents)).not_to have_been_made
    end

    it 'nao passa adiante quando o banco recusa' do
      rejected = mercado_pago_order(status: 'failed', status_detail: 'rejected_by_issuer')
      stub_mercado_pago(:post, '/v1/orders', status: 402, body: rejected)

      expect(pay).to have_attributes(gateway: 'mercado_pago', status: 'failed')
      expect(a_request(:post, stripe_intents)).not_to have_been_made
    end

    it 'pula gateway sem a operacao (Stripe parcelado) e termina como failed' do
      BrasilPagamentos.fallbacks[:card] = %i[stripe]

      expect { pay(installments: 3) }.to raise_error(BrasilPagamentos::UnsupportedOperation)
      expect(BrasilPagamentos::Payment.sole).to have_attributes(status: 'failed',
                                                                status_detail: 'unsupported_operation')
    end

    it 'com token unico (string) usa so o primeiro gateway' do
      stub_request(:post, mp_orders).to_raise(Errno::ECONNREFUSED)

      expect { pay(token: 'mp-token') }.to raise_error(BrasilPagamentos::GatewayError) { |e| expect(e).to be_unprocessed }
      expect(a_request(:post, stripe_intents)).not_to have_been_made
    end

    it 'considera so os gateways com token' do
      stub_json(:post, stripe_intents, body: stripe_intent)

      expect(pay(token: { stripe: 'pm_card' }).gateway).to eq('stripe')
      expect { pay(token: { efi: 'x' }) }.to raise_error(ArgumentError)
    end
  end
end
