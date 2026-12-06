# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BrasilPagamentos::Gateways::MercadoPago do
  subject(:gateway) { BrasilPagamentos.gateway(:mercado_pago) }

  let(:payment) do
    create(:brasil_pagamentos_payment, amount: '10.50',
                                       payer: { email: 'a@example.com', first_name: 'Ana', document: '123.456.789-09' })
  end

  describe '#create_pix' do
    it 'cria a order com Pix e devolve o QR code' do
      request = stub_mercado_pago(:post, '/v1/orders', body: mercado_pago_pix_order(reference: payment.reference))

      response = gateway.create_pix(payment, expires_in: 30.minutes)

      expect(response).to have_attributes(id: 'ORD01TEST', transaction_id: 'PAY01TEST', status: 'pending',
                                          status_detail: 'waiting_transfer', external_reference: payment.reference)
      expect(response.pix).to eq(qr_code: '00020126pix', image: 'data:image/png;base64,iVBORw0KGgo=',
                                 ticket_url: 'https://mp.test/ticket')
      expect(request.with(headers: { 'Authorization' => "Bearer #{BrasilPagamentosHelpers::MERCADO_PAGO_TOKEN}",
                                     'X-Idempotency-Key' => payment.idempotency_key })).to have_been_made
    end

    it 'envia valores como string, a referencia e o pagador (CPF)' do
      stub_mercado_pago(:post, '/v1/orders', body: mercado_pago_pix_order)

      gateway.create_pix(payment, expires_in: 30.minutes)

      expect(a_request(:post, "#{BrasilPagamentosHelpers::MERCADO_PAGO_URL}/v1/orders").with do |request|
        body = JSON.parse(request.body)
        body['total_amount'] == '10.50' && body['processing_mode'] == 'automatic' &&
          body['external_reference'] == payment.reference &&
          body['payer'] == { 'email' => 'a@example.com', 'first_name' => 'Ana',
                             'identification' => { 'type' => 'CPF', 'number' => '12345678909' } } &&
          body.dig('transactions', 'payments', 0) == {
            'amount' => '10.50', 'expiration_time' => 'PT30M',
            'payment_method' => { 'id' => 'pix', 'type' => 'bank_transfer' }
          }
      end).to have_been_made
    end
  end

  describe '#create_card' do
    let(:payment) { create(:brasil_pagamentos_payment, :card, amount: 100) }

    it 'cria a order com o token do cartao' do
      stub_mercado_pago(:post, '/v1/orders', body: mercado_pago_order)

      response = gateway.create_card(payment, token: 'card-token', payment_method_id: 'master', installments: 3,
                                              card_type: :credit_card)

      expect(response.status).to eq('approved')
      expect(a_request(:post, "#{BrasilPagamentosHelpers::MERCADO_PAGO_URL}/v1/orders").with do |request|
        JSON.parse(request.body).dig('transactions', 'payments', 0, 'payment_method') ==
          { 'id' => 'master', 'type' => 'credit_card', 'token' => 'card-token', 'installments' => 3 }
      end).to have_been_made
    end

    it 'trata a order recusada como resultado, mesmo com HTTP de erro' do
      rejected = mercado_pago_order(status: 'failed', status_detail: 'rejected_by_issuer')
      stub_mercado_pago(:post, '/v1/orders', status: 402, body: rejected)

      response = gateway.create_card(payment, token: 't', payment_method_id: 'visa', installments: 1,
                                              card_type: :credit_card)

      expect(response).to have_attributes(status: 'failed', status_detail: 'rejected_by_issuer')
    end

    it '3DS: devolve a URL do desafio em next_action' do
      challenge = mercado_pago_order(status: 'action_required', status_detail: 'pending_challenge', payment_method: {
                                       'id' => 'master', 'type' => 'credit_card',
                                       'transaction_security' => { 'url' => 'https://3ds.mp/challenge' }
                                     })
      stub_mercado_pago(:post, '/v1/orders', body: challenge)

      response = gateway.create_card(payment, token: 't', payment_method_id: 'master', installments: 1,
                                              card_type: :credit_card)

      expect(response).to have_attributes(status: 'pending',
                                          next_action: { type: 'redirect',
                                                         url: 'https://3ds.mp/challenge' })
    end

    it 'exige a bandeira' do
      expect { gateway.create_card(payment, token: 't', installments: 1, card_type: :credit_card) }
        .to raise_error(ArgumentError)
    end

    it 'levanta GatewayError com o codigo do erro' do
      stub_mercado_pago(:post, '/v1/orders', status: 400,
                                             body: { errors: [{ code: 'invalid_card_token', message: 'x' }] })

      expect do
        gateway.create_card(payment, token: 't', payment_method_id: 'visa', installments: 1, card_type: :credit_card)
      end
        .to raise_error(BrasilPagamentos::GatewayError) { |error|
          expect(error).to have_attributes(status: 400, code: 'invalid_card_token', rejected?: true)
        }
    end
  end

  describe 'status' do
    {
      %w[processed accredited] => 'approved',
      %w[processed partially_refunded] => 'partially_refunded',
      %w[action_required waiting_transfer] => 'pending',
      %w[processing in_process] => 'processing',
      %w[canceled expired] => 'expired',
      %w[failed expired] => 'expired',
      %w[refunded refunded] => 'refunded',
      %w[charged_back in_process] => 'charged_back',
      %w[algo_novo x] => 'processing'
    }.each do |(status, detail), expected|
      it "#{status}/#{detail} -> #{expected}" do
        stub_mercado_pago(:get, '/v1/orders/ORD01TEST', body: mercado_pago_order(status:, status_detail: detail))

        expect(gateway.fetch('ORD01TEST').status).to eq(expected)
      end
    end
  end

  describe 'erros de comunicacao' do
    it 'timeout vira GatewayError que pode ser repetido' do
      stub_request(:get, "#{BrasilPagamentosHelpers::MERCADO_PAGO_URL}/v1/orders/ORD1").to_timeout

      expect { gateway.fetch('ORD1') }.to raise_error(BrasilPagamentos::GatewayError) { |error| expect(error).not_to be_rejected }
    end

    it '5xx e 429 podem ser repetidos' do
      stub_mercado_pago(:get, '/v1/orders/ORD1', status: 503, body: {})
      expect { gateway.fetch('ORD1') }.to raise_error(BrasilPagamentos::GatewayError) { |error| expect(error).not_to be_rejected }

      stub_mercado_pago(:get, '/v1/orders/ORD1', status: 429, body: {})
      expect { gateway.fetch('ORD1') }.to raise_error(BrasilPagamentos::GatewayError) { |error| expect(error).not_to be_rejected }
    end

    it 'resposta que nao e JSON' do
      stub_request(:get, "#{BrasilPagamentosHelpers::MERCADO_PAGO_URL}/v1/orders/ORD1").to_return(status: 502,
                                                                                                  body: '<html>')

      expect { gateway.fetch('ORD1') }.to raise_error(BrasilPagamentos::GatewayError, /invalida/)
    end

    it 'sem access_token' do
      BrasilPagamentos.gateways[:mercado_pago] = {}

      expect { gateway.fetch('ORD1') }.to raise_error(BrasilPagamentos::ConfigurationError)
    end
  end

  describe '#refund' do
    let(:payment) do
      create(:brasil_pagamentos_payment, :approved, external_id: 'ORD01TEST', transaction_id: 'PAY01TEST')
    end

    it 'total: corpo vazio' do
      stub_mercado_pago(:post, '/v1/orders/ORD01TEST/refund',
                        body: mercado_pago_order(status: 'refunded', status_detail: 'refunded'))

      response = gateway.refund(payment, amount_cents: nil, idempotency_key: 'k1')

      expect(response.status).to eq('refunded')
      expect(a_request(:post, "#{BrasilPagamentosHelpers::MERCADO_PAGO_URL}/v1/orders/ORD01TEST/refund")
        .with(headers: { 'X-Idempotency-Key' => 'k1' }) { |request| request.body.blank? }).to have_been_made
    end

    it 'parcial: valor e transacao; busca a order se a resposta nao a trouxer' do
      stub_mercado_pago(:post, '/v1/orders/ORD01TEST/refund', body: { 'id' => 'REF1' })
      stub_mercado_pago(:get, '/v1/orders/ORD01TEST', body: mercado_pago_order(status_detail: 'partially_refunded'))

      response = gateway.refund(payment, amount_cents: 2_500, idempotency_key: 'k2')

      expect(response.status).to eq('partially_refunded')
      expect(a_request(:post, "#{BrasilPagamentosHelpers::MERCADO_PAGO_URL}/v1/orders/ORD01TEST/refund")
        .with(body: { transactions: [{ id: 'PAY01TEST', amount: '25.00' }] })).to have_been_made
    end
  end

  describe '#cancel' do
    it 'cancela a order' do
      payment = create(:brasil_pagamentos_payment, external_id: 'ORD01TEST')
      stub_mercado_pago(:post, '/v1/orders/ORD01TEST/cancel',
                        body: mercado_pago_order(status: 'canceled', status_detail: 'canceled'))

      expect(gateway.cancel(payment, idempotency_key: 'k').status).to eq('canceled')
    end
  end
end
