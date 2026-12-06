# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    # Gateway de mentira para desenvolvimento e testes, sem rede.
    #   - Pix: fica pendente; simule o pagamento com Fake.pay!(payment)
    #   - Cartao: aprova, a menos que o token seja Fake::REJECTED_TOKEN
    #
    #   BrasilPagamentos.default_gateway = :fake
    class Fake < Base
      REJECTED_TOKEN = 'rejected'

      def initialize(**)
        super()
      end

      # Simula a confirmacao do Pix (o que o webhook faria).
      def self.pay!(payment)
        payment.apply!(Response.new(id: payment.external_id, transaction_id: payment.transaction_id,
                                    status: 'approved', status_detail: 'accredited',
                                    external_reference: payment.reference))
      end

      def create_pix(payment, expires_in:) # rubocop:disable Lint/UnusedMethodArgument
        response(payment, 'pending', 'waiting_transfer',
                 pix: { qr_code: "00020126fake#{payment.reference}",
                        image: "https://pix.example.com/#{payment.reference}.png",
                        ticket_url: "https://pix.example.com/#{payment.reference}" })
      end

      def create_card(payment, token:, **)
        return response(payment, 'failed', 'rejected_by_issuer') if token == REJECTED_TOKEN

        response(payment, 'approved', 'accredited')
      end

      def fetch(id)
        payment = BrasilPagamentos::Payment.find_by!(external_id: id)
        response(payment, payment.status, payment.status_detail)
      end

      def refund(payment, amount_cents:, **)
        total = amount_cents.nil? || payment.refunded_cents + amount_cents >= payment.amount_cents
        if total
          response(payment, 'refunded',
                   'refunded')
        else
          response(payment, 'partially_refunded', 'partially_refunded')
        end
      end

      def cancel(payment, **)
        response(payment, 'canceled', 'canceled')
      end

      def verify_webhook!(_request)
        raise InvalidSignature, 'o gateway fake nao recebe webhooks'
      end

      private

      def response(payment, status, detail, pix: nil)
        Response.new(id: payment.external_id || "fake-#{payment.reference}",
                     transaction_id: payment.transaction_id || "fake-tx-#{payment.reference}",
                     status:, status_detail: detail, external_reference: payment.reference, pix:)
      end
    end
  end
end
