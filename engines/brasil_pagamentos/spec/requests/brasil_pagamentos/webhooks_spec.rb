# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'POST /payments/webhooks/:gateway' do
  include ActiveJob::TestHelper

  let(:order_id) { 'ORD01M28P44G5FG8RJPM579EH56FV' }
  let(:body) { { action: 'order.processed', type: 'order', data: { id: order_id, status: 'processed' } } }

  def deliver(headers: mercado_pago_webhook_headers(data_id: order_id), query: "data.id=#{order_id}&type=order",
              payload: body, gateway: 'mercado_pago')
    post "/payments/webhooks/#{gateway}?#{query}", params: payload.to_json, headers:
  end

  context 'com assinatura valida' do
    it 'responde 200, registra o evento e agenda o processamento' do
      expect { deliver }.to have_enqueued_job(BrasilPagamentos::ProcessWebhookEventJob)

      expect(response).to have_http_status(:ok)
      expect(BrasilPagamentos::WebhookEvent.sole).to have_attributes(
        gateway: 'mercado_pago', topic: 'order', action: 'order.processed', resource_ids: [order_id], processed_at: nil
      )
    end

    it 'ignora a mesma entrega repetida' do
      headers = mercado_pago_webhook_headers(data_id: order_id)
      deliver(headers:)

      expect { deliver(headers:) }.not_to have_enqueued_job(BrasilPagamentos::ProcessWebhookEventJob)
      expect(response).to have_http_status(:ok)
      expect(BrasilPagamentos::WebhookEvent.count).to eq(1)
    end

    it 'so registra topicos que nao mudam pagamentos' do
      expect { deliver(query: "data.id=#{order_id}&type=payment") }.not_to have_enqueued_job

      expect(response).to have_http_status(:ok)
      expect(BrasilPagamentos::WebhookEvent.sole).to be_processed
    end
  end

  it 'fluxo completo: Pix criado, pago e confirmado pelo webhook' do
    stub_mercado_pago(:post, '/v1/orders', body: mercado_pago_pix_order(id: order_id))
    payment = BrasilPagamentos.pix(amount: 100, payer: { email: 'a@example.com' })
    stub_mercado_pago(:get, "/v1/orders/#{order_id}",
                      body: mercado_pago_order(id: order_id, reference: payment.reference))

    perform_enqueued_jobs { deliver }

    expect(payment.reload).to be_approved
  end

  context 'com assinatura invalida' do
    it 'responde 401 e nao registra nada' do
      deliver(headers: mercado_pago_webhook_headers(data_id: order_id, secret: 'outro-segredo'))

      expect(response).to have_http_status(:unauthorized)
      expect(BrasilPagamentos::WebhookEvent.count).to eq(0)
    end

    it 'quando o data.id da URL foi trocado' do
      deliver(query: 'data.id=ORD999&type=order')
      expect(response).to have_http_status(:unauthorized)
    end

    it 'sem o header x-signature' do
      deliver(headers: { 'Content-Type' => 'application/json' })
      expect(response).to have_http_status(:unauthorized)
    end
  end

  it 'gateway desconhecido responde 404' do
    deliver(gateway: 'nao-existe')
    expect(response).to have_http_status(:not_found)
  end

  it 'gateway sem webhooks (fake) responde 401' do
    deliver(gateway: 'fake')
    expect(response).to have_http_status(:unauthorized)
  end
end
