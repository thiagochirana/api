# frozen_string_literal: true

require 'rails_helper'

RSpec.describe BrasilPagamentos::Gateways::Efi do
  subject(:gateway) { BrasilPagamentos.gateway(:efi) }

  before { stub_efi_tokens }

  let(:payer) do
    { email: 'a@example.com', name: 'Ana Souza', document: '123.456.789-09', phone_number: '(11) 99999-0000' }
  end

  def cob(txid, status: 'ATIVA', pix: nil, created: Time.current)
    { 'txid' => txid, 'status' => status, 'loc' => { 'id' => 7 }, 'valor' => { 'original' => '10.50' },
      'calendario' => { 'criacao' => created.iso8601, 'expiracao' => 3600 }, 'pixCopiaECola' => '000201efi',
      'pix' => pix }.compact
  end

  def refund(amount, status)
    [{ 'endToEndId' => 'E1', 'valor' => '10.50', 'devolucoes' => [{ 'valor' => amount, 'status' => status }] }]
  end

  def refund(amount, status)
    [{ 'endToEndId' => 'E1', 'valor' => '10.50', 'devolucoes' => [{ 'valor' => amount, 'status' => status }] }]
  end

  describe 'Pix' do
    let(:payment) do
      create(:brasil_pagamentos_payment, gateway: 'efi', amount: '10.50', payer:, description: 'Pedido 1')
    end
    let(:txid) { payment.reference.delete('-') }

    context 'quando cria a cobranca' do
      before do
        stub_json(:put, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/cob/#{txid}", status: 201, body: cob(txid))
        stub_json(:get, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/loc/7/qrcode",
                  body: { qrcode: '000201efi', imagemQrcode: 'data:image/svg+xml;base64,PHN2Zz4=',
                          linkVisualizacao: 'https://efi/v' })
      end

      it 'usa o txid da referencia e busca o QR code' do
        response = gateway.create_pix(payment, expires_in: 1.hour)

        expect(response).to have_attributes(id: txid, status: 'pending', external_reference: payment.reference)
        expect(response.pix).to eq(qr_code: '000201efi', image: 'data:image/svg+xml;base64,PHN2Zz4=',
                                   ticket_url: 'https://efi/v')
      end

      it 'envia validade, devedor, valor e chave' do
        gateway.create_pix(payment, expires_in: 1.hour)

        expect(a_request(:put, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/cob/#{txid}").with(
                 headers: { 'Authorization' => 'Bearer pix-token' },
                 body: { calendario: { expiracao: 3600 }, devedor: { cpf: '12345678909', nome: 'Ana Souza' },
                         valor: { original: '10.50' }, chave: 'chave@example.com', solicitacaoPagador: 'Pedido 1' }
               )).to have_been_made
      end
    end

    it 'repeticao da criacao (txid_duplicado) busca a cob existente' do
      stub_json(:put, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/cob/#{txid}",
                status: 409, body: { nome: 'txid_duplicado', mensagem: 'x' })
      stub_json(:get, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/cob/#{txid}", body: cob(txid))

      expect(gateway.create_pix(payment, expires_in: 1.hour).id).to eq(txid)
    end

    it 'status: pago, expirado, removido e devolucoes' do
      paid = [{ 'endToEndId' => 'E1', 'valor' => '10.50' }]
      {
        cob(txid, status: 'CONCLUIDA', pix: paid) => 'approved',
        cob(txid, created: 2.hours.ago) => 'expired',
        cob(txid, status: 'REMOVIDA_PELO_USUARIO_RECEBEDOR') => 'canceled',
        cob(txid, status: 'CONCLUIDA', pix: refund('5.00', 'DEVOLVIDO')) => 'partially_refunded',
        cob(txid, status: 'CONCLUIDA', pix: refund('10.50', 'EM_PROCESSAMENTO')) => 'refunded',
        cob(txid, status: 'CONCLUIDA', pix: refund('10.50', 'NAO_REALIZADO')) => 'approved'
      }.each do |body, expected|
        stub_json(:get, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/cob/#{txid}", body:)
        expect(gateway.fetch(txid).status).to eq(expected), "esperava #{expected} para #{body['status']}"
      end
    end

    it 'devolucao pelo endToEndId e cancelamento' do
      paid = create(:brasil_pagamentos_payment, :approved, gateway: 'efi', external_id: txid, transaction_id: 'E2E1',
                                                           amount: 10)
      stub_json(:put, %r{/v2/pix/E2E1/devolucao/\w+}, status: 201, body: { status: 'EM_PROCESSAMENTO' })
      stub_json(:get, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/cob/#{txid}", body: cob(txid, status: 'CONCLUIDA'))

      gateway.refund(paid, amount_cents: 400, idempotency_key: 'a-b-c')
      expect(a_request(:put, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/pix/E2E1/devolucao/abc")
               .with(body: { valor: '4.00' }))
        .to have_been_made

      stub_json(:patch, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/cob/#{txid}",
                body: cob(txid, status: 'REMOVIDA_PELO_USUARIO_RECEBEDOR'))
      expect(gateway.cancel(paid).status).to eq('canceled')
    end

    it 'reaproveita o token OAuth' do
      stub_json(:get, %r{/v2/cob/}, body: cob(txid))

      2.times { gateway.fetch(txid) }

      expect(a_request(:post, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/oauth/token")).to have_been_made.once
    end

    it 'registra o webhook com hmac e ignorar=' do
      stub_json(:put, %r{/v2/webhook/}, body: {})

      gateway.register_pix_webhook!

      expect(a_request(:put, "#{BrasilPagamentosHelpers::EFI_PIX_URL}/v2/webhook/chave%40example.com").with(
               headers: { 'x-skip-mtls-checking' => 'true' },
               body: { webhookUrl: 'https://api.example.com/payments/webhooks/efi?hmac=efi-hmac&ignorar=' }
             )).to have_been_made
    end

    it 'exige certificado e chave Pix' do
      BrasilPagamentos.gateways[:efi] = BrasilPagamentos.gateways[:efi].merge(certificate: nil)
      expect do
        BrasilPagamentos.gateway(:efi).fetch(txid)
      end.to raise_error(BrasilPagamentos::ConfigurationError, /certificado/)

      BrasilPagamentos.gateways[:efi] =
        BrasilPagamentos.gateways[:efi].merge(certificate: Base64.strict_encode64('lixo'))
      expect do
        BrasilPagamentos.gateway(:efi).fetch(txid)
      end.to raise_error(BrasilPagamentos::ConfigurationError, /invalido/)
    end
  end

  describe 'cartao' do
    let(:payment) { create(:brasil_pagamentos_payment, :card, gateway: 'efi', amount: '59.90', payer:) }

    def charge(card_type: :credit_card)
      gateway.create_card(payment, token: 'efi-token', installments: 2, card_type:)
    end

    it 'cobra em um passo com os dados do cliente e a URL de notificacao' do
      stub_json(:post, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/one-step",
                body: { code: 200, data: { charge_id: 123, status: 'approved', total: 5990 } })

      expect(charge).to have_attributes(id: '123', status: 'processing', external_reference: payment.reference)
      expect(a_request(:post, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/one-step").with(
               headers: { 'Authorization' => 'Bearer charges-token' },
               body: {
                 items: [{ name: 'Pagamento', value: 5990, amount: 1 }],
                 metadata: { custom_id: payment.reference,
                             notification_url: 'https://api.example.com/payments/webhooks/efi?hmac=efi-hmac' },
                 payment: { credit_card: { installments: 2, payment_token: 'efi-token',
                                           customer: { name: 'Ana Souza', email: 'a@example.com',
                                                       phone_number: '11999990000', cpf: '12345678909' } } }
               }
             )).to have_been_made
    end

    it 'recusado' do
      stub_json(:post, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/one-step",
                body: { data: { charge_id: 9, status: 'unpaid',
                                refusal: { reason: 'Saldo insuficiente', retry: true } } })

      expect(charge).to have_attributes(status: 'failed', status_detail: 'Saldo insuficiente')
    end

    it 'debito nao e suportado' do
      expect { charge(card_type: :debit_card) }.to raise_error(BrasilPagamentos::UnsupportedOperation)
    end

    it 'reembolso e cancelamento' do
      paid = create(:brasil_pagamentos_payment, :card, :approved, gateway: 'efi', external_id: '123')
      stub_json(:post, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/card/123/refund", body: { code: 200 })
      stub_json(:put, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/123/cancel", body: { code: 200 })
      stub_json(:get, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/123",
                body: { data: { charge_id: 123, status: 'paid' } })

      gateway.refund(paid, amount_cents: 1_000, idempotency_key: 'k')
      gateway.cancel(paid)

      expect(a_request(:post, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/card/123/refund")
               .with(body: { amount: 1000 }))
        .to have_been_made
      expect(a_request(:put, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/123/cancel")).to have_been_made
    end

    it 'resolve o token da notificacao nas cobrancas' do
      stub_json(:get, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/notification/tok1", body: { data: [
                  { 'identifiers' => { 'charge_id' => 123 } }, { 'identifiers' => { 'charge_id' => 123 } }
                ] })
      stub_json(:get, "#{BrasilPagamentosHelpers::EFI_CHARGES_URL}/v1/charge/123",
                body: { data: { charge_id: 123, status: 'paid', custom_id: 'ref-x' } })

      expect(gateway.responses_for('charge', ['tok1'])).to contain_exactly(
        have_attributes(id: '123', status: 'approved', external_reference: 'ref-x')
      )
    end
  end
end
