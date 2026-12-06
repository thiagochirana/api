# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    # Mercado Pago, Checkout Transparente via API de Orders (recomendada pelo
    # Mercado Pago para integracoes novas).
    # https://www.mercadopago.com.br/developers/pt/docs/checkout-api-orders/overview
    #
    # Configuracao: BrasilPagamentos.gateways[:mercado_pago] = { access_token:, webhook_secret: }
    # Webhooks: no painel, evento "Order (Mercado Pago)" apontando para
    # https://<api>/<montagem da engine>/webhooks/mercado_pago
    class MercadoPago < Base
      BASE_URL = 'https://api.mercadopago.com'

      # status da order -> status do BrasilPagamentos::Payment.
      # https://www.mercadopago.com.br/developers/pt/docs/checkout-api-orders/payment-management/status/order-status
      STATUSES = {
        'created' => 'pending',
        'action_required' => 'pending', # Pix aguardando, desafio 3DS...
        'processing' => 'processing',
        'in_review' => 'processing',
        'processed' => 'approved',
        'failed' => 'failed',
        'canceled' => 'canceled',
        'expired' => 'expired',
        'refunded' => 'refunded',
        'charged_back' => 'charged_back'
      }.freeze

      def initialize(access_token: nil, webhook_secret: nil, base_url: BASE_URL, timeout: 20)
        super()
        @client = Client.new(access_token:, base_url:, timeout:)
        @webhook = Webhook.new(webhook_secret)
      end

      def create_pix(payment, expires_in:)
        create_order(payment, payment_method: { id: 'pix', type: 'bank_transfer' },
                              expiration_time: expires_in&.iso8601)
      end

      def create_card(payment, token:, installments:, card_type:, payment_method_id: nil)
        raise ArgumentError, 'Mercado Pago exige payment_method_id (bandeira do cartao)' if payment_method_id.blank?

        create_order(payment, payment_method: { id: payment_method_id, type: card_type.to_s, token:, installments: })
      end

      def fetch(id)
        parse(@client.get("/v1/orders/#{ERB::Util.url_encode(id)}"))
      end

      # Total: corpo vazio. Parcial: valor + id da transacao.
      def refund(payment, amount_cents:, idempotency_key:)
        body = { transactions: [{ id: payment.transaction_id, amount: format_amount(amount_cents) }] } if amount_cents
        order_action(payment, 'refund', body, idempotency_key)
      end

      def cancel(payment, idempotency_key:)
        order_action(payment, 'cancel', nil, idempotency_key)
      end

      def verify_webhook!(request)
        @webhook.verify!(request)
      end

      # Topico "order"; os demais (ex.: "payment" da API antiga) so ficam registrados.
      def syncable?(notification)
        notification.topic == 'order' && super
      end

      private

      def create_order(payment, payment_method:, expiration_time: nil)
        transaction = { amount: format_amount(payment.amount_cents), payment_method:, expiration_time: }.compact
        body = {
          type: 'online',
          processing_mode: 'automatic',
          total_amount: format_amount(payment.amount_cents),
          external_reference: payment.reference,
          payer: payer(payment.payer),
          transactions: { payments: [transaction] }
        }

        parse(@client.post('/v1/orders', body, idempotency_key: payment.idempotency_key))
      end

      # Se a resposta nao trouxer a order, busca o estado atualizado.
      def order_action(payment, action, body, idempotency_key)
        data = @client.post("/v1/orders/#{ERB::Util.url_encode(payment.external_id)}/#{action}", body, idempotency_key:)
        data['status'].present? && data['id'].present? ? parse(data) : fetch(payment.external_id)
      end

      def parse(order)
        transaction = order.dig('transactions', 'payments', 0) || {}
        method = transaction['payment_method'] || {}

        Response.new(
          id: order['id'],
          transaction_id: transaction['id'],
          status: status_for(order['status'], order['status_detail']),
          status_detail: order['status_detail'],
          external_reference: order['external_reference'],
          pix: pix(method),
          next_action: next_action(method),
          raw: order
        )
      end

      def pix(method)
        image = "data:image/png;base64,#{method['qr_code_base64']}" if method['qr_code_base64'].present?
        { qr_code: method['qr_code'], image:, ticket_url: method['ticket_url'] }.compact.presence
      end

      # Desafio 3DS: o front exibe a URL (iframe) e depois consulta o pagamento.
      def next_action(method)
        url = method.dig('transaction_security', 'url')
        { type: 'redirect', url: } if url.present?
      end

      def status_for(status, detail)
        return 'partially_refunded' if status == 'processed' && detail == 'partially_refunded'
        return 'expired' if detail == 'expired'

        STATUSES.fetch(status.to_s, 'processing')
      end

      # { email:, first_name:, last_name:, document: (CPF ou CNPJ) }
      def payer(payer)
        payer = payer.to_h.symbolize_keys
        document = payer[:document].to_s.gsub(/\D/, '')
        identification = { type: document.length == 14 ? 'CNPJ' : 'CPF', number: document } if document.present?

        { email: payer[:email], first_name: payer[:first_name], last_name: payer[:last_name], identification: }.compact
      end
    end
  end
end
