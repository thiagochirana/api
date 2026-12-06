# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    class MercadoPago < Base
      # HTTP com a API do Mercado Pago.
      class Client
        def initialize(access_token:, base_url:, timeout:)
          @access_token = access_token
          @http = HttpClient.new(base_url:, timeout:)
        end

        def get(path) = request(:get, path)

        # O Mercado Pago exige X-Idempotency-Key em toda criacao/alteracao.
        def post(path, body = nil, idempotency_key:)
          request(:post, path, body, 'X-Idempotency-Key' => idempotency_key)
        end

        private

        def request(verb, path, body = nil, headers = {})
          if @access_token.blank?
            raise ConfigurationError,
                  'Mercado Pago sem access_token (BrasilPagamentos.gateways[:mercado_pago])'
          end

          result = @http.request(verb, path, json: body,
                                             headers: headers.merge('Authorization' => "Bearer #{@access_token}"))
          # Uma order com pagamento recusado pode vir com status HTTP de erro: se
          # o corpo e uma order, e resultado (failed), nao erro.
          return result.body if result.success? || order?(result.body)

          raise GatewayError.new(status: result.status, code: error_code(result.body), body: result.body)
        end

        def order?(data)
          data.is_a?(Hash) && data['id'].to_s.start_with?('ORD') && data['status'].present?
        end

        def error_code(data)
          return unless data.is_a?(Hash)

          data.dig('errors', 0, 'code') || data['error'] || data['code']
        end
      end
    end
  end
end
