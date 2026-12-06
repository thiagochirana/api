# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    # Stripe (PaymentIntents): cartao e Pix.
    #
    # Configuracao: BrasilPagamentos.gateways[:stripe] = { secret_key:, webhook_secret: }
    # Webhook: endpoint https://<api>/<montagem>/webhooks/stripe com os eventos
    # payment_intent.* e charge.refunded / charge.dispute.created.
    #
    # Cartao: o front cria o PaymentMethod (pm_...) com Stripe.js / SDK mobile e
    # envia como token. Se vier next_action (3DS), o front conclui com o
    # client_secret (stripe.handleNextAction).
    class Stripe < Base
      BASE_URL = 'https://api.stripe.com'
      PIX_EXPIRATION = (60..1_209_600) # segundos (Stripe: 60 s a 14 dias)

      def initialize(secret_key: nil, webhook_secret: nil, api_version: nil, webhook_tolerance: 300,
                     base_url: BASE_URL, timeout: 20)
        super()
        @secret_key = secret_key
        @api_version = api_version
        @http = HttpClient.new(base_url:, timeout:)
        @webhook = Webhook.new(webhook_secret, tolerance: webhook_tolerance)
      end

      def create_pix(payment, expires_in:)
        seconds = (expires_in || 4.hours).to_i.clamp(PIX_EXPIRATION)
        create_intent(payment, payment_method_types: ['pix'],
                               payment_method_data: { type: 'pix', billing_details: billing(payment.payer) },
                               payment_method_options: { pix: { expires_after_seconds: seconds } })
      end

      # Parcelamento no Brasil ainda nao implementado: o fallback pula a Stripe.
      def create_card(payment, token:, installments:, card_type:, payment_method_id: nil) # rubocop:disable Lint/UnusedMethodArgument
        raise UnsupportedOperation, 'Stripe: parcelamento nao suportado por este adapter' if installments.to_i > 1

        create_intent(payment, payment_method: token, payment_method_types: ['card'])
      end

      def fetch(id)
        parse(request(:get, "/v1/payment_intents/#{ERB::Util.url_encode(id)}?expand[]=latest_charge"))
      end

      def refund(payment, amount_cents:, idempotency_key:)
        request(:post, '/v1/refunds', { payment_intent: payment.external_id, amount: amount_cents }.compact,
                idempotency_key:)
        fetch(payment.external_id)
      end

      def cancel(payment, idempotency_key:)
        parse(request(:post, "/v1/payment_intents/#{ERB::Util.url_encode(payment.external_id)}/cancel", {},
                      idempotency_key:))
      end

      def verify_webhook!(request)
        @webhook.verify!(request)
      end

      private

      def create_intent(payment, params)
        body = intent_body(payment).merge(params)
        parse(request(:post, '/v1/payment_intents', body, idempotency_key: payment.idempotency_key))
      rescue GatewayError => e
        # Cartao recusado: 402 com o PaymentIntent no erro -> resultado, nao excecao.
        intent = e.body.is_a?(Hash) ? e.body.dig('error', 'payment_intent') : nil
        intent.is_a?(Hash) ? parse(intent) : raise
      end

      def intent_body(payment)
        {
          amount: payment.amount_cents, currency: payment.currency.downcase, confirm: true,
          description: payment.description, receipt_email: payer_email(payment.payer),
          metadata: { reference: payment.reference }, expand: ['latest_charge']
        }.compact
      end

      def request(verb, path, body = nil, idempotency_key: nil)
        raise ConfigurationError, 'Stripe sem secret_key (BrasilPagamentos.gateways[:stripe])' if @secret_key.blank?

        result = @http.request(verb, path, form: body, headers: headers(idempotency_key))
        return result.body if result.success?

        raise GatewayError.new(status: result.status, body: result.body,
                               code: result.body.dig('error', 'decline_code') || result.body.dig('error', 'code'))
      end

      def headers(idempotency_key)
        { 'Authorization' => "Bearer #{@secret_key}", 'Idempotency-Key' => idempotency_key,
          'Stripe-Version' => @api_version }.compact
      end

      def parse(intent)
        charge = intent['latest_charge'].is_a?(Hash) ? intent['latest_charge'] : nil

        Response.new(
          id: intent['id'],
          transaction_id: charge&.dig('id') || intent['latest_charge'],
          status: Status.resolve(intent, charge),
          status_detail: intent.dig('last_payment_error', 'decline_code') ||
                         intent.dig('last_payment_error', 'code') || intent['status'],
          external_reference: intent.dig('metadata', 'reference'),
          pix: pix(intent['next_action']),
          next_action: next_action(intent),
          # A Stripe recomenda nao guardar o client_secret.
          raw: intent.except('client_secret')
        )
      end

      def pix(action)
        qr = action&.dig('pix_display_qr_code')
        return unless qr

        { qr_code: qr['data'], image: qr['image_url_png'], ticket_url: qr['hosted_instructions_url'] }.compact
      end

      def next_action(intent)
        action = intent['next_action']
        return if intent['status'] != 'requires_action' || action.nil? || action['pix_display_qr_code']

        url = action.dig('redirect_to_url', 'url')
        url ? { type: 'redirect', url: } : { type: 'client_sdk', client_secret: intent['client_secret'] }
      end

      def billing(payer)
        payer = payer.to_h.symbolize_keys
        name = [payer[:first_name], payer[:last_name]].compact_blank.join(' ').presence
        { email: payer[:email], name:, tax_id: payer[:document].to_s.gsub(/\D/, '').presence }.compact
      end

      def payer_email(payer)
        payer.to_h.with_indifferent_access[:email]
      end

      # status do PaymentIntent (+ charge) -> status do BrasilPagamentos::Payment.
      module Status
        module_function

        def resolve(intent, charge)
          case intent['status']
          when 'succeeded' then succeeded(charge)
          when 'processing', 'requires_capture' then 'processing'
          when 'requires_payment_method' then payment_failed(intent)
          when 'canceled' then 'canceled'
          else 'pending' # requires_action, requires_confirmation
          end
        end

        def succeeded(charge)
          return 'approved' unless charge
          return 'charged_back' if charge['disputed']
          return 'refunded' if charge['refunded']

          charge['amount_refunded'].to_i.positive? ? 'partially_refunded' : 'approved'
        end

        # Sem pagamento apos uma tentativa: recusado (ou Pix expirado).
        def payment_failed(intent)
          error = intent['last_payment_error']
          return 'pending' unless error

          error['code'] == 'payment_intent_payment_attempt_expired' ? 'expired' : 'failed'
        end
      end
    end
  end
end
