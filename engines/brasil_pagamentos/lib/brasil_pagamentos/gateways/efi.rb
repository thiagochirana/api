# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    # Efi (antiga Gerencianet): Pix pela API Pix (mTLS) e cartao pela API Cobrancas.
    #
    # Configuracao (BrasilPagamentos.gateways[:efi]):
    #   client_id:, client_secret:       credenciais da aplicacao (producao ou homologacao)
    #   sandbox:                         true = homologacao
    #   pix_key:                         chave Pix que recebe
    #   certificate:, certificate_password: certificado .p12/.pem (caminho ou base64) -- so Pix
    #   webhook_url:                     https://<api>/<montagem>/webhooks/efi
    #   webhook_secret:                  segredo enviado como ?hmac= nos webhooks
    #   allowed_ips:                     IPs de origem aceitos (padrao: IP publicado pela Efi; [] desliga)
    #
    # Webhook do Pix: registre uma vez com BrasilPagamentos.gateway(:efi).register_pix_webhook!
    # Cartao: o front gera o payment_token com a lib payment-token-efi e envia como token;
    # o payer precisa de name, document (CPF), email e phone_number (exigencias da Efi).
    class Efi < Base
      def initialize(client_id: nil, client_secret: nil, sandbox: false, pix_key: nil, certificate: nil,
                     certificate_password: nil, webhook_url: nil, webhook_secret: nil,
                     allowed_ips: Webhook::DEFAULT_IPS, timeout: 20)
        super()
        @credentials = { client_id:, client_secret:, sandbox:, timeout: }
        @pix_key = pix_key
        @certificate = [certificate, certificate_password]
        @webhook_url = webhook_url
        @webhook_secret = webhook_secret
        @webhook = Webhook.new(webhook_secret, allowed_ips:)
      end

      # txid = referencia sem hifens (32 caracteres): PUT idempotente.
      def create_pix(payment, expires_in:)
        txid = payment.reference.delete('-')
        cob = pix_api.create(txid, cob_body(payment, expires_in))
        parse_cob(cob, qrcode: pix_api.qrcode(cob.dig('loc', 'id')))
      rescue GatewayError => e
        raise unless e.code == 'txid_duplicado' # repeticao da mesma criacao

        fetch(txid)
      end

      def create_card(payment, token:, installments:, card_type:, payment_method_id: nil) # rubocop:disable Lint/UnusedMethodArgument
        raise UnsupportedOperation, 'Efi: so cartao de credito' unless card_type.to_s == 'credit_card'

        charge = charges_api.one_step(Charge.body(payment, token:, installments:, notification_url: notification_url))
        parse_charge(charge, reference: payment.reference)
      end

      # Pix: txid (32 hex). Cartao: charge_id numerico.
      def fetch(id)
        charge_id?(id) ? parse_charge(charges_api.find(id)) : parse_cob(pix_api.find(id))
      end

      def refund(payment, amount_cents:, idempotency_key:)
        if payment.pix?
          amount = format_amount(amount_cents || payment.refundable_cents)
          pix_api.refund(payment.transaction_id, idempotency_key.delete('-'), amount)
        else
          charges_api.refund(payment.external_id, amount_cents)
        end
        fetch(payment.external_id)
      end

      def cancel(payment, **)
        return parse_cob(pix_api.cancel(payment.external_id)) if payment.pix?

        charges_api.cancel(payment.external_id)
        fetch(payment.external_id)
      end

      def verify_webhook!(request)
        @webhook.verify!(request)
      end

      # Cartao: o webhook so traz o token; as cobrancas vem da consulta dele.
      def responses_for(topic, resource_ids)
        return super unless topic == 'charge'

        charge_ids = resource_ids.flat_map { charges_api.notification(it) }
                                 .filter_map { it.dig('identifiers', 'charge_id')&.to_s }.uniq
        super(topic, charge_ids)
      end

      # A Efi envia para <url>/pix; "ignorar=" absorve o sufixo como parametro.
      def register_pix_webhook!(url = @webhook_url)
        raise ConfigurationError, 'Efi sem webhook_url/webhook_secret' if url.blank? || @webhook_secret.blank?

        pix_api.register_webhook(pix_key!, "#{url}?#{{ hmac: @webhook_secret }.to_query}&ignorar=")
      end

      private

      def pix_api
        @pix_api ||= Pix.new(**@credentials, certificate: @certificate[0], certificate_password: @certificate[1])
      end

      def charges_api
        @charges_api ||= Charges.new(**@credentials)
      end

      def pix_key!
        @pix_key.presence || raise(ConfigurationError, 'Efi sem pix_key (BrasilPagamentos.gateways[:efi])')
      end

      def notification_url
        "#{@webhook_url}?#{{ hmac: @webhook_secret }.to_query}" if @webhook_url.present?
      end

      def charge_id?(id)
        id.to_s.match?(/\A\d+\z/)
      end

      def cob_body(payment, expires_in)
        {
          calendario: { expiracao: (expires_in || 24.hours).to_i },
          devedor: Charge.debtor(payment.payer),
          valor: { original: format_amount(payment.amount_cents) },
          chave: pix_key!,
          solicitacaoPagador: payment.description&.truncate(140)
        }.compact
      end

      def parse_cob(cob, qrcode: nil)
        received = Array(cob['pix']).first || {}
        Response.new(
          id: cob['txid'], transaction_id: received['endToEndId'], status: PixStatus.resolve(cob),
          status_detail: cob['status'], external_reference: reference(cob['txid']), raw: cob,
          pix: { qr_code: qrcode&.dig('qrcode') || cob['pixCopiaECola'], image: qrcode&.dig('imagemQrcode'),
                 ticket_url: qrcode&.dig('linkVisualizacao') }.compact.presence
        )
      end

      def parse_charge(charge, reference: nil)
        status = charge['status'].to_s
        Response.new(
          id: charge['charge_id'].to_s, status: CHARGE_STATUSES.fetch(status, 'processing'),
          status_detail: charge.dig('refusal', 'reason') || charge['reason'].presence || status,
          external_reference: reference || charge['custom_id'], raw: charge
        )
      end

      # txid (32 hex) -> referencia (UUID) do pagamento.
      def reference(txid)
        return unless txid.to_s.match?(/\A\h{32}\z/)

        txid.unpack('a8a4a4a4a12').join('-')
      end
    end
  end
end
