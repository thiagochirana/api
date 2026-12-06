# frozen_string_literal: true

module BrasilPagamentos
  # Webhook recebido (ja autenticado). Guardado para auditoria e para
  # descartar entregas repetidas (mesmo gateway + event_key).
  class WebhookEvent < ApplicationRecord
    belongs_to :payment, optional: true

    # Corpo bruto do webhook (pode trazer dados do pagador): cifrado em repouso.
    serialize :payload, coder: JSON, type: Hash
    encrypts :payload

    scope :pending, -> { where(processed_at: nil) }

    # Devolve o evento criado, ou nil se ja tinha sido recebido.
    def self.record!(gateway, notification, processed: false)
      # insert ... ON CONFLICT DO NOTHING: entrega repetida nao gera erro nem evento novo.
      result = insert( # rubocop:disable Rails/SkipsModelValidations
        { gateway: gateway.to_s, event_key: notification.event_key, topic: notification.topic,
          action: notification.action, resource_ids: notification.resource_ids,
          payload: notification.payload, processed_at: (Time.current if processed) },
        unique_by: %i[gateway event_key], returning: :id
      )
      find(result.rows.first.first) if result.rows.any?
    end

    def processed?
      processed_at.present?
    end
  end
end
