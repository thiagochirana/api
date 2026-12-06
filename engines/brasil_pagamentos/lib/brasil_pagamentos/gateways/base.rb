# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    # Resultado normalizado de qualquer gateway.
    #   status:      um dos BrasilPagamentos::Payment.statuses (pending, approved, failed...)
    #   pix:         { qr_code:, image:, ticket_url: }  (image: data URI ou URL para <img src>)
    #   next_action: acao pendente do comprador, ex.:
    #                { type: 'redirect', url: }             desafio 3DS em pagina/iframe
    #                { type: 'client_sdk', client_secret: } concluir no SDK do gateway (Stripe)
    Response = Data.define(:id, :transaction_id, :status, :status_detail, :external_reference, :pix,
                           :next_action, :raw) do
      def initialize(id:, status:, transaction_id: nil, status_detail: nil, external_reference: nil, pix: nil,
                     next_action: nil, raw: {})
        super
      end
    end

    # Webhook ja autenticado.
    #   resource_ids: recursos no gateway a buscar de novo (um webhook pode trazer varios)
    #   event_key:    identifica a entrega (deduplicacao)
    Notification = Data.define(:resource_ids, :topic, :action, :event_key, :payload)

    # Contrato de um gateway. Para adicionar um novo:
    #
    #   class MeuGateway < BrasilPagamentos::Gateways::Base
    #     def initialize(api_key:) ... end
    #     ...metodos abaixo...
    #   end
    #   BrasilPagamentos.register_gateway(:meu_gateway, MeuGateway)
    #
    # Operacao nao oferecida: raise BrasilPagamentos::UnsupportedOperation (o fallback pula o gateway).
    class Base
      # Cria a cobranca Pix. Deve devolver Response com `pix`.
      def create_pix(payment, expires_in:)
        raise NotImplementedError
      end

      # token: token do cartao gerado no front pelo SDK deste gateway.
      # payment_method_id: bandeira (so alguns gateways usam). card_type: :credit_card / :debit_card.
      def create_card(payment, token:, installments:, card_type:, payment_method_id: nil)
        raise NotImplementedError
      end

      # Estado atual no gateway (fonte da verdade nos webhooks).
      def fetch(id)
        raise NotImplementedError
      end

      # amount_cents: nil = reembolso total.
      def refund(payment, amount_cents:, idempotency_key:)
        raise NotImplementedError
      end

      def cancel(payment, idempotency_key:)
        raise NotImplementedError
      end

      # Autentica o webhook e devolve uma Notification, ou levanta InvalidSignature.
      def verify_webhook!(request)
        raise NotImplementedError
      end

      # O webhook muda o estado de algum pagamento? (os demais so ficam registrados)
      def syncable?(notification)
        notification.resource_ids.any?
      end

      # Estado atual de cada recurso notificado (roda no job, fora da requisicao).
      def responses_for(_topic, resource_ids)
        resource_ids.map { fetch(it) }
      end

      private

      # 1050 centavos -> "10.50"
      def format_amount(cents)
        format('%<units>d.%<cents>02d', units: cents / 100, cents: cents % 100)
      end

      def to_cents(value)
        BrasilPagamentos.to_cents(value)
      end
    end
  end
end
