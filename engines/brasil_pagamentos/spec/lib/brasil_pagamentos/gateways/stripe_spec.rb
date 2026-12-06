# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BrasilPagamentos::Gateways::Stripe do
  subject(:gateway) { BrasilPagamentos.gateway(:stripe) }

  let(:payment) do
    create(:brasil_pagamentos_payment, gateway: 'stripe', amount: '100.00',
                                       payer: { email: 'a@example.com', first_name: 'Ana', document: '123.456.789-09' })
  end

  describe '#create_pix' do
    let(:pix_action) do
      { 'type' => 'pix_display_qr_code',
        'pix_display_qr_code' => { 'data' => '000201stripe', 'image_url_png' => 'https://qr.png',
                                   'hosted_instructions_url' => 'https://pay.stripe.com/x' } }
    end

    before do
      stub_json(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents",
                body: stripe_intent(status: 'requires_action', latest_charge: nil, next_action: pix_action))
    end

    it 'devolve o QR code do PaymentIntent' do
      response = gateway.create_pix(payment, expires_in: 30.minutes)

      expect(response).to have_attributes(id: 'pi_1', status: 'pending', next_action: nil)
      expect(response.pix).to eq(qr_code: '000201stripe', image: 'https://qr.png',
                                 ticket_url: 'https://pay.stripe.com/x')
    end

    it 'confirma no servidor com Pix, validade, pagador e referencia' do
      gateway.create_pix(payment, expires_in: 30.minutes)

      expect(a_request(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents").with do |request|
        body = Rack::Utils.parse_nested_query(request.body)
        body.values_at('amount', 'currency', 'confirm', 'payment_method_types') == ['10000', 'brl', 'true', ['pix']] &&
          body.dig('payment_method_options', 'pix', 'expires_after_seconds') == '1800' &&
          body.dig('payment_method_data', 'billing_details') == { 'email' => 'a@example.com', 'name' => 'Ana',
                                                                  'tax_id' => '12345678909' } &&
          body.dig('metadata', 'reference') == payment.reference &&
          request.headers['Idempotency-Key'] == payment.idempotency_key
      end).to have_been_made
    end
  end

  describe '#create_card' do
    let(:payment) { create(:brasil_pagamentos_payment, :card, gateway: 'stripe') }

    def charge(installments: 1)
      gateway.create_card(payment, token: 'pm_card', installments:, card_type: :credit_card)
    end

    it 'aprovado' do
      stub_json(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents", body: stripe_intent)

      expect(charge).to have_attributes(status: 'approved', transaction_id: 'ch_1')
    end

    it '3DS: devolve o client_secret em next_action e nao o guarda no raw' do
      intent = stripe_intent(status: 'requires_action', next_action: { 'type' => 'use_stripe_sdk' })
      stub_json(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents", body: intent)

      response = charge

      expect(response.next_action).to eq(type: 'client_sdk', client_secret: 'pi_1_secret_x')
      expect(response.raw).not_to have_key('client_secret')
    end

    it '3DS por redirecionamento' do
      intent = stripe_intent(status: 'requires_action',
                             next_action: { 'type' => 'redirect_to_url',
                                            'redirect_to_url' => { 'url' => 'https://3ds' } })
      stub_json(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents", body: intent)

      expect(charge.next_action).to eq(type: 'redirect', url: 'https://3ds')
    end

    it 'recusado (402 com o PaymentIntent) vira failed, sem excecao' do
      declined = stripe_intent(status: 'requires_payment_method',
                               last_payment_error: { 'code' => 'card_declined',
                                                     'decline_code' => 'insufficient_funds' })
      stub_json(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents",
                status: 402, body: { error: { type: 'card_error', payment_intent: declined } })

      expect(charge).to have_attributes(status: 'failed', status_detail: 'insufficient_funds')
    end

    it 'erro sem PaymentIntent levanta GatewayError' do
      stub_json(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents",
                status: 400, body: { error: { code: 'resource_missing' } })

      expect { charge }.to raise_error(BrasilPagamentos::GatewayError) { |error| expect(error.code).to eq('resource_missing') }
    end

    it 'parcelado ainda nao e suportado' do
      expect { charge(installments: 3) }.to raise_error(BrasilPagamentos::UnsupportedOperation)
    end
  end

  describe 'status' do
    {
      { status: 'processing' } => 'processing',
      { status: 'requires_capture' } => 'processing',
      { status: 'requires_payment_method' } => 'pending',
      { status: 'requires_payment_method',
        last_payment_error: { 'code' => 'payment_intent_payment_attempt_expired' } } => 'expired',
      { status: 'canceled' } => 'canceled',
      { latest_charge: { 'refunded' => true } } => 'refunded',
      { latest_charge: { 'amount_refunded' => 100 } } => 'partially_refunded',
      { latest_charge: { 'disputed' => true } } => 'charged_back',
      { latest_charge: 'ch_sem_expand' } => 'approved'
    }.each do |attributes, expected|
      it "#{attributes.values.inspect} -> #{expected}" do
        stub_json(:get, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents/pi_1?expand%5B%5D=latest_charge",
                  body: stripe_intent(**attributes))

        expect(gateway.fetch('pi_1').status).to eq(expected)
      end
    end
  end

  describe '#refund e #cancel' do
    let(:payment) { create(:brasil_pagamentos_payment, :approved, gateway: 'stripe', external_id: 'pi_1') }

    before do
      stub_json(:get, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents/pi_1?expand%5B%5D=latest_charge",
                body: stripe_intent(latest_charge: { 'amount_refunded' => 2_500 }))
    end

    it 'reembolso parcial' do
      stub_json(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/refunds", body: { id: 're_1' })

      expect(gateway.refund(payment, amount_cents: 2_500, idempotency_key: 'k').status).to eq('partially_refunded')
      expect(a_request(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/refunds")
        .with(body: { payment_intent: 'pi_1', amount: '2500' })).to have_been_made
    end

    it 'cancela' do
      stub_json(:post, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents/pi_1/cancel",
                body: stripe_intent(status: 'canceled'))

      expect(gateway.cancel(payment, idempotency_key: 'k').status).to eq('canceled')
    end
  end

  it 'sem secret_key' do
    BrasilPagamentos.gateways[:stripe] = {}
    expect { BrasilPagamentos.gateway(:stripe).fetch('pi_1') }.to raise_error(BrasilPagamentos::ConfigurationError)
  end
end
