# frozen_string_literal: true

module BrasilPagamentos
  # Um pagamento (Pix ou cartao) em um gateway. O status espelha o gateway e
  # e atualizado pela resposta da criacao e pelos webhooks.
  #
  # Valores em centavos (amount_cents); `amount` aceita/devolve reais.
  # `payable` (opcional) liga o pagamento a qualquer model do app (pedido, plano...).
  class Payment < ApplicationRecord
    include BrasilPagamentos::Payment::Encryption
    include BrasilPagamentos::Payment::Creation

    enum :kind, { pix: 'pix', credit_card: 'credit_card', debit_card: 'debit_card' }, validate: true
    enum :status, {
      pending: 'pending',                       # aguardando (ex.: Pix nao pago)
      processing: 'processing',                 # em analise no gateway
      approved: 'approved',
      failed: 'failed',                         # recusado
      canceled: 'canceled',
      expired: 'expired',
      refunded: 'refunded',
      partially_refunded: 'partially_refunded',
      charged_back: 'charged_back'              # contestado (chargeback)
    }, default: :pending, validate: true

    belongs_to :payable, polymorphic: true, optional: true
    has_many :webhook_events, dependent: :nullify

    attribute :reference, default: -> { SecureRandom.uuid }
    attribute :idempotency_key, default: -> { SecureRandom.uuid }
    attribute :currency, default: -> { BrasilPagamentos.currency }
    attribute :gateway, default: -> { BrasilPagamentos.default_gateway.to_s }

    validates :reference, :idempotency_key, presence: true
    validates :amount_cents, numericality: { only_integer: true, greater_than: 0 }
    validates :installments, numericality: { only_integer: true, in: 1..24 }, unless: :pix?
    validates :gateway, inclusion: { in: ->(_) { BrasilPagamentos.gateway_names } }
    validate :payer_email_present

    after_commit :instrument_status_change, if: :saved_change_to_status?

    def amount
      amount_cents.to_d / 100 if amount_cents
    end

    def amount=(value)
      self.amount_cents = value.nil? ? nil : BrasilPagamentos.to_cents(value)
    end

    def card?
      credit_card? || debit_card?
    end

    def paid?
      approved? || partially_refunded?
    end

    def refundable_cents
      paid? ? amount_cents - refunded_cents : 0
    end

    def gateway_client
      BrasilPagamentos.gateway(gateway)
    end

    # Aplica o estado vindo do gateway. Idempotente: pode receber a mesma
    # resposta varias vezes (webhooks repetidos).
    def apply!(response, refunded_increment: 0)
      with_lock do
        assign_response(response)
        self.refunded_cents += refunded_increment
        reflect_local_refunds
        self.approved_at ||= Time.current if paid?
        save!
      end
      self
    end

    # Busca o estado atual no gateway e aplica.
    def sync!
      apply!(gateway_client.fetch(external_id))
    end

    # amount: nil = todo o valor ainda nao reembolsado.
    def refund!(amount: nil)
      cents = amount.nil? ? refundable_cents : BrasilPagamentos.to_cents(amount)
      unless cents.positive? && cents <= refundable_cents
        raise BrasilPagamentos::Error, "valor de reembolso invalido (disponivel: #{refundable_cents} centavos)"
      end

      partial = cents < amount_cents
      response = gateway_client.refund(self, amount_cents: (cents if partial), idempotency_key: SecureRandom.uuid)
      apply!(response, refunded_increment: cents)
    end

    # So para pagamentos ainda nao concluidos (ex.: Pix nao pago).
    def cancel!
      raise BrasilPagamentos::Error, "pagamento #{status} nao pode ser cancelado" unless pending? || processing?

      apply!(gateway_client.cancel(self, idempotency_key: SecureRandom.uuid))
    end

    private

    def assign_response(response)
      assign_attributes(external_id: response.id || external_id,
                        transaction_id: response.transaction_id || transaction_id,
                        status: response.status, status_detail: response.status_detail,
                        gateway_response: response.raw.presence || gateway_response)
      assign_pix(response.pix) if response.pix
      self.next_action = response.next_action
    end

    # Gateways que nao expoem reembolso parcial no status (ex.: Efi cartao
    # continua "paid"): usa o valor reembolsado registrado aqui.
    def reflect_local_refunds
      return unless approved? && refunded_cents.positive?

      self.status = refunded_cents >= amount_cents ? :refunded : :partially_refunded
    end

    def assign_pix(pix)
      self.pix_qr_code = pix[:qr_code] if pix[:qr_code]
      self.pix_qr_code_image = pix[:image] if pix[:image]
      self.pix_ticket_url = pix[:ticket_url] if pix[:ticket_url]
    end

    def payer_email_present
      errors.add(:payer, :blank) if payer.to_h.with_indifferent_access[:email].blank?
    end

    # ActiveSupport::Notifications: "status_changed.brasil_pagamentos" e "<status>.brasil_pagamentos".
    # Use BrasilPagamentos.on(:approved) { |payment| ... } para reagir.
    def instrument_status_change
      payload = { payment: self, from: status_before_last_save, to: status }
      ActiveSupport::Notifications.instrument('status_changed.brasil_pagamentos', payload)
      ActiveSupport::Notifications.instrument("#{status}.brasil_pagamentos", payload)
    end
  end
end
