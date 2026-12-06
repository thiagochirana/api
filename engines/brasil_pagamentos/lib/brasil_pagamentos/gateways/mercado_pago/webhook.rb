# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    class MercadoPago < Base
      # Valida a assinatura (x-signature) dos webhooks do Mercado Pago:
      #
      #   x-signature: ts=<timestamp>,v1=<hmac>
      #   manifest:    "id:<data.id>;request-id:<x-request-id>;ts:<ts>;"
      #   v1 == HMAC-SHA256(manifest, assinatura secreta do painel), em hex
      #
      # data.id vem da query string (minusculo, se alfanumerico). Partes
      # ausentes saem do manifest.
      # https://www.mercadopago.com.br/developers/pt/docs/checkout-api-orders/notifications
      class Webhook
        def initialize(secret)
          @secret = secret
        end

        def verify!(request)
          if @secret.blank?
            raise ConfigurationError,
                  'Mercado Pago sem webhook_secret (BrasilPagamentos.gateways[:mercado_pago])'
          end

          payload = parse(request.raw_post)
          data_id = (request.query_parameters['data.id'] || payload.dig('data', 'id')).to_s
          request_id = request.headers['x-request-id'].to_s

          raise InvalidSignature, 'assinatura invalida' unless valid?(request, data_id, request_id)

          notification(request, payload, data_id, request_id)
        end

        private

        def valid?(request, data_id, request_id)
          timestamp, signature = signature_parts(request.headers['x-signature'])
          return false if timestamp.blank? || signature.blank?

          expected = OpenSSL::HMAC.hexdigest('SHA256', @secret, manifest(data_id, request_id, timestamp))
          ActiveSupport::SecurityUtils.secure_compare(expected, signature)
        end

        def manifest(data_id, request_id, timestamp)
          parts = []
          parts << "id:#{data_id.downcase};" if data_id.present?
          parts << "request-id:#{request_id};" if request_id.present?
          parts << "ts:#{timestamp};"
          parts.join
        end

        def signature_parts(header)
          parts = header.to_s.split(',').to_h do |part|
            key, value = part.split('=', 2)
            [key.to_s.strip, value.to_s.strip]
          end
          parts.values_at('ts', 'v1')
        end

        def notification(request, payload, data_id, request_id)
          Notification.new(
            resource_ids: [data_id].compact_blank,
            topic: request.query_parameters['type'] || payload['type'],
            action: payload['action'],
            event_key: request_id.presence || OpenSSL::Digest::SHA256.hexdigest(request.raw_post.to_s),
            payload:
          )
        end

        def parse(body)
          body.present? ? JSON.parse(body) : {}
        rescue JSON::ParserError
          raise InvalidSignature, 'corpo do webhook nao e JSON'
        end
      end
    end
  end
end
