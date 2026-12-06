# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    class Efi < Base
      # Base das duas APIs da Efi: OAuth client_credentials (token em cache) e
      # erros nos formatos { nome, mensagem } (Pix) e { error, error_description } (Cobrancas).
      class Api
        def initialize(client_id:, client_secret:, base_url:, token_path:, timeout:, certificate: nil, private_key: nil)
          @client_id = client_id
          @client_secret = client_secret
          @token_path = token_path
          @http = HttpClient.new(base_url:, timeout:, certificate:, private_key:)
          @cache_key = "efi:#{base_url}:#{client_id}"
        end

        def request(verb, path, json: nil, headers: {})
          result = @http.request(verb, path, json:, headers: headers.merge('Authorization' => "Bearer #{token}"))
          return result.body if result.success?

          raise GatewayError.new(status: result.status, code: error_code(result.body), body: result.body)
        end

        private

        def token
          if @client_id.blank?
            raise ConfigurationError,
                  'Efi sem client_id/client_secret (BrasilPagamentos.gateways[:efi])'
          end

          TokenCache.fetch(@cache_key) do
            result = @http.request(:post, @token_path, json: { grant_type: 'client_credentials' },
                                                       headers: { 'Authorization' => basic_auth })
            unless result.success?
              raise GatewayError.new('Efi recusou as credenciais', status: result.status, body: result.body)
            end

            result.body.values_at('access_token', 'expires_in')
          end
        end

        def basic_auth
          "Basic #{Base64.strict_encode64("#{@client_id}:#{@client_secret}")}"
        end

        def error_code(body)
          return unless body.is_a?(Hash)

          body['nome'] || body['error'] || body['title']
        end
      end
    end
  end
end
