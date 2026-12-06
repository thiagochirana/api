# frozen_string_literal: true

module BrasilPagamentos
  # Busca no gateway o estado atual de cada recurso notificado e aplica nos
  # pagamentos. Nao confia no corpo do webhook: o gateway e a fonte da verdade,
  # o que tambem torna o processamento idempotente e imune a ordem de chegada.
  class ProcessWebhookEventJob < ApplicationJob
    # Gateway fora do ar: tenta de novo (o webhook ja respondeu 200).
    retry_on BrasilPagamentos::GatewayError, wait: :polynomially_longer, attempts: 10
    discard_on ActiveJob::DeserializationError

    def perform(event)
      return if event.processed?

      responses = BrasilPagamentos.gateway(event.gateway).responses_for(event.topic, event.resource_ids)
      payments = responses.filter_map { |response| find_payment(event.gateway, response)&.apply!(response) }

      event.update!(payment: payments.first, processed_at: Time.current)
    end

    private

    # Pela referencia (external_reference) quando o webhook chega antes de
    # gravarmos o id do gateway.
    def find_payment(gateway, response)
      Payment.find_by(gateway:, external_id: response.id) ||
        (Payment.find_by(gateway:, reference: response.external_reference) if response.external_reference.present?)
    end
  end
end
