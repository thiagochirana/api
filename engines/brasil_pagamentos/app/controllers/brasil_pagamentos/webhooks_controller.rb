# frozen_string_literal: true

module BrasilPagamentos
  # POST /webhooks/:gateway(/*path)  (alguns gateways acrescentam sufixos, ex.: Efi /pix)
  #
  # Autentica, registra e responde 200 na hora; o processamento (buscar o
  # estado no gateway e atualizar o pagamento) roda em job. Entregas
  # repetidas sao ignoradas.
  class WebhooksController < ActionController::API
    def create
      return head(:not_found) unless BrasilPagamentos.gateway_registered?(params[:gateway])

      receive(BrasilPagamentos.gateway(params[:gateway]))
      head :ok
    rescue InvalidSignature
      head :unauthorized
    end

    private

    def receive(gateway)
      notification = gateway.verify_webhook!(request)
      syncable = gateway.syncable?(notification)

      event = WebhookEvent.record!(params[:gateway], notification, processed: !syncable)
      ProcessWebhookEventJob.perform_later(event) if event && syncable
    end
  end
end
