# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    class Efi < Base
      # API Cobrancas da Efi (cartao). Valores em centavos.
      # https://dev.efipay.com.br/docs/api-cobrancas/cartao
      class Charges
        URLS = { production: 'https://cobrancas.api.efipay.com.br',
                 sandbox: 'https://cobrancas-h.api.efipay.com.br' }.freeze

        def initialize(client_id:, client_secret:, sandbox:, timeout:)
          @api = Api.new(client_id:, client_secret:, base_url: URLS.fetch(sandbox ? :sandbox : :production),
                         token_path: '/v1/authorize', timeout:)
        end

        def one_step(body) = @api.request(:post, '/v1/charge/one-step', json: body)['data']
        def find(id) = @api.request(:get, "/v1/charge/#{id}")['data']
        def cancel(id) = @api.request(:put, "/v1/charge/#{id}/cancel")

        # amount nil = reembolso total.
        def refund(id, amount_cents)
          @api.request(:post, "/v1/charge/card/#{id}/refund", json: { amount: amount_cents }.compact)
        end

        # Historico de mudancas de status das cobrancas ligadas ao token.
        def notification(token) = @api.request(:get, "/v1/notification/#{ERB::Util.url_encode(token)}")['data']
      end
    end
  end
end
