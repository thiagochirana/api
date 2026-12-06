# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BrasilPagamentos::Gateways::Fake do
  let(:payer) { { email: 'a@example.com' } }

  def card(token)
    BrasilPagamentos.card(amount: 50, token:, payment_method_id: 'visa', payer:, gateway: :fake)
  end

  it 'Pix fica pendente ate Fake.pay!' do
    payment = BrasilPagamentos.pix(amount: 10, payer:, gateway: :fake)
    expect(payment).to be_pending
    expect(payment.pix_qr_code).to be_present

    described_class.pay!(payment)
    expect(payment.reload).to be_approved
  end

  it 'cartao aprova, ou recusa com o token especial' do
    expect(card('qualquer')).to be_approved
    expect(card(described_class::REJECTED_TOKEN)).to be_failed
  end

  it 'reembolsa, cancela e consulta' do
    payment = card('ok')
    payment.refund!(amount: 10)
    expect(payment).to be_partially_refunded
    payment.refund!
    expect(payment).to be_refunded
    expect(payment.sync!).to be_refunded

    expect(BrasilPagamentos.pix(amount: 10, payer:, gateway: :fake).cancel!).to be_canceled
  end

  it 'nao recebe webhooks' do
    expect { described_class.new.verify_webhook!(nil) }.to raise_error(BrasilPagamentos::InvalidSignature)
  end
end
