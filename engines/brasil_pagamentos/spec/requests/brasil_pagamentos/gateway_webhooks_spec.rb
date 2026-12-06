# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Webhooks da Stripe e da Efi' do
  include ActiveJob::TestHelper

  describe 'POST /payments/webhooks/stripe' do
    let(:body) do
      { id: 'evt_1', type: 'payment_intent.succeeded',
        data: { object: { id: 'pi_1', object: 'payment_intent' } } }.to_json
    end

    it 'valida a assinatura e aprova o pagamento' do
      payment = create(:brasil_pagamentos_payment, gateway: 'stripe', external_id: 'pi_1')
      stub_json(:get, "#{BrasilPagamentosHelpers::STRIPE_URL}/v1/payment_intents/pi_1?expand%5B%5D=latest_charge",
                body: stripe_intent(reference: payment.reference))

      perform_enqueued_jobs { post '/payments/webhooks/stripe', params: body, headers: stripe_webhook_headers(body) }

      expect(response).to have_http_status(:ok)
      expect(payment.reload).to be_approved
      expect(BrasilPagamentos::WebhookEvent.sole).to have_attributes(event_key: 'evt_1', resource_ids: ['pi_1'])
    end

    it 'eventos de charge apontam para o PaymentIntent' do
      charge = { id: 'evt_2', type: 'charge.refunded',
                 data: { object: { id: 'ch_1', object: 'charge', payment_intent: 'pi_9' } } }.to_json

      post '/payments/webhooks/stripe', params: charge, headers: stripe_webhook_headers(charge)

      expect(BrasilPagamentos::WebhookEvent.sole.resource_ids).to eq(['pi_9'])
    end

    it 'rejeita assinatura invalida ou antiga' do
      post '/payments/webhooks/stripe', params: body, headers: stripe_webhook_headers(body, secret: 'outro')
      expect(response).to have_http_status(:unauthorized)

      post '/payments/webhooks/stripe', params: body,
                                        headers: stripe_webhook_headers(body, timestamp: 10.minutes.ago.to_i)
      expect(response).to have_http_status(:unauthorized)
    end
  end

  describe 'POST /payments/webhooks/efi' do
    before { stub_efi_tokens }

    let(:payment) { create(:brasil_pagamentos_payment, gateway: 'efi', amount: '10.50') }
    let(:txid) { payment.reference.delete('-') }
    let(:pix_body) do
      { pix: [{ endToEndId: 'E1', txid:, valor: '10.50' }, { endToEndId: 'E2', valor: '1.00' }] }.to_json
    end

    it 'Pix: aceita o sufixo /pix, valida o hmac e aprova pelo txid' do
      stub_json(:get, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/cob/#{txid}",
                body: { txid:, status: 'CONCLUIDA', valor: { original: '10.50' },
                        pix: [{ endToEndId: 'E1', valor: '10.50' }] })

      perform_enqueued_jobs do
        post "/payments/webhooks/efi/pix?hmac=#{BrasilPagamentosHelpers::EFI_WEBHOOK_SECRET}&ignorar=",
             params: pix_body, headers: { 'Content-Type' => 'application/json' }
      end

      expect(response).to have_http_status(:ok)
      expect(payment.reload).to have_attributes(status: 'approved', transaction_id: 'E1')
      expect(BrasilPagamentos::WebhookEvent.sole.resource_ids).to eq([txid])
    end

    it 'Pix: o sufixo pode vir no parametro ignorar' do
      post "/payments/webhooks/efi?hmac=#{BrasilPagamentosHelpers::EFI_WEBHOOK_SECRET}&ignorar=/pix",
           params: pix_body, headers: { 'Content-Type' => 'application/json' }

      expect(response).to have_http_status(:ok)
    end

    it 'cartao: consulta o token e aprova a cobranca' do
      card = create(:brasil_pagamentos_payment, :card, gateway: 'efi', external_id: '123')
      stub_json(:get, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/notification/tok1",
                body: { data: [{ identifiers: { charge_id: 123 }, status: { current: 'paid' } }] })
      stub_json(:get, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/123",
                body: { data: { charge_id: 123, status: 'paid' } })

      perform_enqueued_jobs do
        post "/payments/webhooks/efi?hmac=#{BrasilPagamentosHelpers::EFI_WEBHOOK_SECRET}", params: { notification: 'tok1' }
      end

      expect(card.reload).to be_approved
    end

    it 'rejeita hmac errado e IP fora da lista' do
      post '/payments/webhooks/efi/pix?hmac=errado', params: pix_body, headers: { 'Content-Type' => 'application/json' }
      expect(response).to have_http_status(:unauthorized)

      BrasilPagamentos.gateways[:efi] = BrasilPagamentos.gateways[:efi].merge(allowed_ips: ['34.193.116.226'])
      post "/payments/webhooks/efi/pix?hmac=#{BrasilPagamentosHelpers::EFI_WEBHOOK_SECRET}",
           params: pix_body, headers: { 'Content-Type' => 'application/json' }
      expect(response).to have_http_status(:unauthorized)
    end

    it 'notificacao sem Pix nosso so fica registrada' do
      body = { pix: [{ endToEndId: 'E9', valor: '1.00' }] }.to_json

      expect do
        post "/payments/webhooks/efi/pix?hmac=#{BrasilPagamentosHelpers::EFI_WEBHOOK_SECRET}",
             params: body, headers: { 'Content-Type' => 'application/json' }
      end.not_to have_enqueued_job

      expect(BrasilPagamentos::WebhookEvent.sole).to be_processed
    end
  end
end
