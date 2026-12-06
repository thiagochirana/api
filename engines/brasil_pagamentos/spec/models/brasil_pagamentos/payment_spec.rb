# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BrasilPagamentos::Payment do
  let(:payer) { { email: 'comprador@example.com', first_name: 'Ana', document: '12345678909' } }

  describe 'validacoes' do
    subject(:payment) { build(:brasil_pagamentos_payment) }

    it { is_expected.to belong_to(:payable).optional }

    it 'exige valor positivo e e-mail do pagador' do
      payment.assign_attributes(amount: 0, payer: {})

      expect(payment).not_to be_valid
      expect(payment.errors).to include(:amount_cents, :payer)
    end

    it 'exige parcelas validas no cartao' do
      payment.assign_attributes(kind: :credit_card, installments: 0)
      expect(payment).not_to be_valid
    end

    it 'rejeita gateway nao registrado' do
      payment.gateway = 'desconhecido'
      expect(payment).not_to be_valid
    end
  end

  describe '#amount' do
    it 'converte reais em centavos sem erro de ponto flutuante' do
      expect(build(:brasil_pagamentos_payment, amount: 0.29).amount_cents).to eq(29)
      expect(build(:brasil_pagamentos_payment, amount: '1234.56').amount).to eq(BigDecimal('1234.56'))
    end
  end

  describe '.create_pix!' do
    it 'grava o pagamento e o QR code' do
      stub_mercado_pago(:post, '/v1/orders', body: mercado_pago_pix_order)
      order = create(:user)

      payment = BrasilPagamentos.pix(amount: 99.9, payer:, payable: order, description: 'Pedido 1', expires_in: 1.hour)

      expect(payment).to be_persisted.and be_pending
      expect(payment).to have_attributes(kind: 'pix', amount_cents: 9_990, gateway: 'mercado_pago', payable: order,
                                         external_id: 'ORD01TEST', pix_qr_code: '00020126pix',
                                         pix_qr_code_image: 'data:image/png;base64,iVBORw0KGgo=', pix_ticket_url: 'https://mp.test/ticket')
      expect(payment.expires_at).to be_within(1.minute).of(1.hour.from_now)
    end

    it 'mantem o pagamento pendente se o gateway estiver fora do ar' do
      stub_request(:post, "#{BrasilPagamentosHelpers::MERCADO_PAGO_URL}/v1/orders").to_timeout

      expect { BrasilPagamentos.pix(amount: 10, payer:) }.to raise_error(BrasilPagamentos::GatewayError)
      expect(described_class.sole).to be_pending
    end
  end

  describe '.create_card!' do
    def pay(token: 'card-token')
      BrasilPagamentos.card(amount: 150, token:, payment_method_id: 'master', installments: 3, payer:)
    end

    it 'aprovado' do
      stub_mercado_pago(:post, '/v1/orders', body: mercado_pago_order)

      payment = pay

      expect(payment).to be_approved
      expect(payment).to have_attributes(kind: 'credit_card', installments: 3, approved_at: be_present)
    end

    it 'recusado pelo emissor' do
      rejected = mercado_pago_order(status: 'failed', status_detail: 'rejected_by_issuer')
      stub_mercado_pago(:post, '/v1/orders', status: 402, body: rejected)

      expect(pay).to have_attributes(status: 'failed', status_detail: 'rejected_by_issuer')
    end

    it 'pedido recusado pelo gateway (4xx) marca como failed e levanta' do
      stub_mercado_pago(:post, '/v1/orders', status: 400, body: { errors: [{ code: 'invalid_card_token' }] })

      expect { pay }.to raise_error(BrasilPagamentos::GatewayError)
      expect(described_class.sole).to have_attributes(status: 'failed', status_detail: 'invalid_card_token')
    end
  end

  describe 'notificacoes de status' do
    let(:payment) { create(:brasil_pagamentos_payment, external_id: 'ORD01TEST') }
    let(:approved) { BrasilPagamentos::Gateways::Response.new(id: 'ORD01TEST', status: 'approved', status_detail: 'accredited') }

    it 'avisa quem assinou com BrasilPagamentos.on, uma vez por mudanca' do
      received = []
      subscriber = BrasilPagamentos.on(:approved) { |p| received << p.id }

      payment.apply!(approved)
      payment.apply!(approved)

      expect(received).to eq([payment.id])
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end

    it 'informa o status anterior em status_changed' do
      events = []
      subscriber = ActiveSupport::Notifications.subscribe('status_changed.brasil_pagamentos') { |e| events << e.payload }

      payment.apply!(approved)

      expect(events).to contain_exactly(include(from: 'pending', to: 'approved', payment:))
    ensure
      ActiveSupport::Notifications.unsubscribe(subscriber)
    end
  end

  describe '#refund!' do
    let(:payment) { create(:brasil_pagamentos_payment, :approved, amount: 100, external_id: 'ORD01TEST') }

    it 'parcial e depois o restante' do
      stub_mercado_pago(:post, '/v1/orders/ORD01TEST/refund',
                        body: mercado_pago_order(status_detail: 'partially_refunded'))
      payment.refund!(amount: 30)
      expect(payment).to have_attributes(status: 'partially_refunded', refunded_cents: 3_000, refundable_cents: 7_000)

      stub_mercado_pago(:post, '/v1/orders/ORD01TEST/refund',
                        body: mercado_pago_order(status: 'refunded', status_detail: 'refunded'))
      payment.refund!
      expect(payment).to have_attributes(status: 'refunded', refunded_cents: 10_000, refundable_cents: 0)
    end

    it 'rejeita valor acima do disponivel ou pagamento nao pago' do
      expect { payment.refund!(amount: 101) }.to raise_error(BrasilPagamentos::Error)
      expect { create(:brasil_pagamentos_payment).refund! }.to raise_error(BrasilPagamentos::Error)
    end
  end

  describe '#cancel!' do
    it 'cancela pagamento pendente' do
      payment = create(:brasil_pagamentos_payment, external_id: 'ORD01TEST')
      stub_mercado_pago(:post, '/v1/orders/ORD01TEST/cancel',
                        body: mercado_pago_order(status: 'canceled', status_detail: 'canceled'))

      expect(payment.cancel!).to be_canceled
    end

    it 'nao cancela pagamento aprovado' do
      expect { create(:brasil_pagamentos_payment, :approved).cancel! }.to raise_error(BrasilPagamentos::Error)
    end
  end

  describe '#sync!' do
    it 'aplica o estado atual do gateway' do
      payment = create(:brasil_pagamentos_payment, external_id: 'ORD01TEST')
      stub_mercado_pago(:get, '/v1/orders/ORD01TEST', body: mercado_pago_order)

      expect(payment.sync!).to be_approved
    end
  end
end
