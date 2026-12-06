# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    class Efi < Base
      # Webhooks da Efi. Sem assinatura no corpo; a Efi recomenda, quando o mTLS
      # nao e validado pelo servidor, um segredo na URL (?hmac=) + lista de IPs.
      #
      #   Pix:    POST <url>/pix  JSON { "pix": [ { "txid", "endToEndId", ... } ] }
      #   Cartao: POST <url>      form notification=<token>  (consultado depois na API)
      class Webhook
        # IP de origem informado pela Efi (dev.efipay.com.br/docs/api-pix/webhooks).
        DEFAULT_IPS = %w[34.193.116.226].freeze

        def initialize(secret, allowed_ips:)
          @secret = secret
          @allowed_ips = allowed_ips
        end

        def verify!(request)
          authenticate!(request)

          token = request.request_parameters['notification']
          token.present? ? charge_notification(token) : pix_notification(request)
        end

        private

        def authenticate!(request)
          raise ConfigurationError, 'Efi sem webhook_secret (BrasilPagamentos.gateways[:efi])' if @secret.blank?
          unless ActiveSupport::SecurityUtils.secure_compare(request.query_parameters['hmac'].to_s, @secret)
            raise InvalidSignature, 'hmac invalido'
          end
          return if @allowed_ips.blank? || @allowed_ips.include?(request.remote_ip)

          raise InvalidSignature, "IP nao autorizado: #{request.remote_ip}"
        end

        # O token e o mesmo durante toda a vida da cobranca: nao serve para
        # deduplicar. Repetir e inofensivo (o job consulta o estado atual).
        def charge_notification(token)
          Notification.new(resource_ids: [token], topic: 'charge', action: 'notification',
                           event_key: SecureRandom.uuid, payload: { 'notification' => token })
        end

        # Pix recebidos sem txid (transferencia direta para a chave) nao sao nossos.
        def pix_notification(request)
          payload = JSON.parse(request.raw_post.presence || '{}')
          pix = Array(payload['pix'])
          txids = pix.filter_map { it['txid'].presence }.uniq

          Notification.new(resource_ids: txids, topic: 'pix', action: 'pix', event_key: pix_key(pix), payload:)
        rescue JSON::ParserError
          raise InvalidSignature, 'corpo do webhook nao e JSON'
        end

        def pix_key(pix)
          "pix:#{pix.filter_map { it['endToEndId'] }.sort.join(',').presence || SecureRandom.uuid}"
        end
      end
    end
  end
end
