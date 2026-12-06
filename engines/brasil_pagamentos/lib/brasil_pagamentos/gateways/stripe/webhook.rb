# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    class Stripe < Base
      # Valida o header Stripe-Signature:
      #   Stripe-Signature: t=<timestamp>,v1=<hmac>[,v1=...]
      #   v1 == HMAC-SHA256("<t>.<corpo cru>", segredo do endpoint whsec_...), em hex
      # Rejeita timestamps fora da tolerancia (padrao 300 s, como os SDKs da Stripe).
      class Webhook
        def initialize(secret, tolerance:)
          @secret = secret
          @tolerance = tolerance
        end

        def verify!(request)
          raise ConfigurationError, 'Stripe sem webhook_secret (BrasilPagamentos.gateways[:stripe])' if @secret.blank?

          body = request.raw_post.to_s
          raise InvalidSignature, 'assinatura invalida' unless valid?(request.headers['Stripe-Signature'], body)

          notification(JSON.parse(body))
        rescue JSON::ParserError
          raise InvalidSignature, 'corpo do webhook nao e JSON'
        end

        private

        def valid?(header, body)
          timestamp, signatures = parse(header)
          return false if timestamp.nil? || signatures.empty?
          return false if (Time.now.to_i - timestamp).abs > @tolerance

          expected = OpenSSL::HMAC.hexdigest('SHA256', @secret, "#{timestamp}.#{body}")
          signatures.any? { ActiveSupport::SecurityUtils.secure_compare(expected, it) }
        end

        def parse(header)
          pairs = header.to_s.split(',').map { it.split('=', 2).map(&:strip) }
          timestamp = pairs.find { |key, _| key == 't' }&.last
          [timestamp&.to_i, pairs.filter_map { |key, value| value if key == 'v1' }]
        end

        # payment_intent.* traz o PaymentIntent; charge.*, refund e disputa
        # apontam para ele em payment_intent.
        def notification(event)
          object = event.dig('data', 'object') || {}
          intent = object['object'] == 'payment_intent' ? object['id'] : object['payment_intent']

          Notification.new(resource_ids: [intent].compact_blank, topic: event['type'], action: event['type'],
                           event_key: event['id'].presence || SecureRandom.uuid, payload: event)
        end
      end
    end
  end
end
