# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BrasilPagamentos::ProcessWebhookEventJob do
  let(:event) do
    BrasilPagamentos::WebhookEvent.create!(gateway: 'mercado_pago', event_key: 'req-1', topic: 'order',
                                           resource_ids: ['ORD01TEST'])
  end

  it 'busca a order e aprova o pagamento (Pix pago)' do
    payment = create(:brasil_pagamentos_payment, external_id: 'ORD01TEST')
    stub_mercado_pago(:get, '/v1/orders/ORD01TEST', body: mercado_pago_order(reference: payment.reference))

    described_class.perform_now(event)

    expect(payment.reload).to be_approved
    expect(event.reload).to have_attributes(payment:, processed_at: be_present)
  end

  it 'encontra pela referencia quando o webhook chega antes do id do gateway' do
    payment = create(:brasil_pagamentos_payment)
    stub_mercado_pago(:get, '/v1/orders/ORD01TEST', body: mercado_pago_order(reference: payment.reference))

    described_class.perform_now(event)

    expect(payment.reload).to have_attributes(status: 'approved', external_id: 'ORD01TEST')
  end

  it 'marca como processado mesmo sem pagamento correspondente' do
    stub_mercado_pago(:get, '/v1/orders/ORD01TEST', body: mercado_pago_order(reference: 'de-outro-sistema'))

    described_class.perform_now(event)

    expect(event.reload).to be_processed
  end

  it 'nao processa de novo' do
    event.update!(processed_at: Time.current)

    described_class.perform_now(event)

    expect(a_request(:get, /orders/)).not_to have_been_made
  end

  it 'tenta de novo se o gateway falhar' do
    stub_mercado_pago(:get, '/v1/orders/ORD01TEST', status: 503, body: {})

    expect { described_class.perform_now(event) }.to have_enqueued_job(described_class)
    expect(event.reload).not_to be_processed
  end
end
