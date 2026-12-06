# frozen_string_literal: true

module BrasilPagamentos
  class Payment
    # Criacao de cobrancas, com fallback entre gateways.
    #
    # O pagamento e gravado antes de chamar o gateway: assim um webhook que
    # chegue antes da resposta ja encontra o registro (pela referencia), e uma
    # falha de rede nao perde o pagamento.
    #
    # Fallback (BrasilPagamentos.fallbacks): se um gateway falhar, tenta o proximo, no
    # mesmo registro (attempts guarda as falhas). Passa para o proximo quando:
    #   - o gateway nao esta configurado ou nao oferece a operacao;
    #   - Pix: qualquer falha que nao seja recusa do pedido (4xx);
    #   - cartao: so quando o pedido com certeza nao foi processado (nao
    #     conectou, 429, 503) -- evita cobrar duas vezes.
    # Cartao recusado pelo banco (status failed) nao e falha: nao ha fallback.
    module Creation
      extend ActiveSupport::Concern

      class_methods do
        # BrasilPagamentos.pix(amount: 99.90, payer: { email:, first_name:, document: }, payable: pedido)
        #   expires_in: validade do QR code (padrao 24h; cada gateway tem seus limites)
        #   gateway:    forca um gateway (sem fallback)
        # Opcionais: description, payable, metadata.
        def create_pix!(amount:, payer:, expires_in: 24.hours, gateway: nil, **attributes)
          gateways = BrasilPagamentos.gateways_for(:pix, gateway)
          payment = create!(kind: :pix, amount:, payer:, expires_at: expires_in&.from_now, gateway: gateways.first,
                            **attributes)
          payment.submit(gateways, :pix) { |client| client.create_pix(payment, expires_in:) }
        end

        # BrasilPagamentos.card(amount:, token:, installments: 3, payer: { email: }, payment_method_id: 'master')
        #   token: gerado no front pelo SDK do gateway; vale uma vez. Como cada
        #          gateway tem o seu, para usar fallback passe um por gateway:
        #          token: { mercado_pago: '...', stripe: 'pm_...' }
        #   payment_method_id: bandeira (visa, master, elo...); exigida pelo Mercado Pago
        #   card_type: :credit_card (padrao) ou :debit_card
        def create_card!(amount:, token:, payer:, installments: 1, card_type: :credit_card, payment_method_id: nil,
                         gateway: nil, **attributes)
          tokens = token.is_a?(Hash) ? token.transform_keys(&:to_s) : nil
          gateways = BrasilPagamentos.gateways_for(:card, gateway)
          gateways = tokens ? gateways.select { tokens.key?(it) } : gateways.first(1)
          raise ArgumentError, 'nenhum token de cartao para os gateways configurados' if gateways.empty?

          payment = create!(kind: card_type, amount:, payer:, installments:, gateway: gateways.first, **attributes)
          payment.submit(gateways, :card) do |client, name|
            client.create_card(payment, token: tokens ? tokens[name] : token, installments:, card_type:,
                                        payment_method_id:)
          end
        end
      end

      FALLBACK_ERRORS = [BrasilPagamentos::GatewayError, BrasilPagamentos::ConfigurationError, BrasilPagamentos::UnsupportedOperation].freeze

      def submit(gateways, kind)
        gateways.each_with_index do |name, index|
          switch_gateway!(name) if index.positive?
          begin
            return apply!(yield(gateway_client, name))
          rescue *FALLBACK_ERRORS => e
            record_attempt!(name, e)
            next if index < gateways.size - 1 && fallback?(e, kind)

            fail_with!(e)
            raise
          end
        end
      end

      private

      def fallback?(error, kind)
        return true unless error.is_a?(BrasilPagamentos::GatewayError)
        return false if error.rejected?

        kind == :pix || error.unprocessed?
      end

      # Recusa definitiva ou nada configurado: failed. Falha temporaria: segue
      # pending (o webhook ou sync! atualizam depois).
      def fail_with!(error)
        if error.is_a?(BrasilPagamentos::GatewayError)
          return unless error.rejected?

          update!(status: :failed, status_detail: error.code.presence || "http_#{error.status}")
        else
          update!(status: :failed, status_detail: error.class.name.demodulize.underscore)
        end
      end

      def switch_gateway!(name)
        update!(gateway: name, idempotency_key: SecureRandom.uuid, external_id: nil, transaction_id: nil,
                status: :pending, status_detail: nil)
      end

      def record_attempt!(name, error)
        attempt = { gateway: name, error: error.class.name, code: error.try(:code),
                    message: error.message.truncate(200), at: Time.current.iso8601 }.compact
        update!(attempts: attempts + [attempt])
      end
    end
  end
end
