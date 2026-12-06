# frozen_string_literal: true

require 'rails'
require 'json'
require 'net/http'
require 'openssl'
require 'securerandom'
require 'brasil_pagamentos/version'
require 'base64'
require 'brasil_pagamentos/errors'
require 'brasil_pagamentos/http_client'
require 'brasil_pagamentos/token_cache'
require 'brasil_pagamentos/gateways/base'
require 'brasil_pagamentos/gateways/mercado_pago'
require 'brasil_pagamentos/gateways/mercado_pago/client'
require 'brasil_pagamentos/gateways/mercado_pago/webhook'
require 'brasil_pagamentos/gateways/stripe'
require 'brasil_pagamentos/gateways/stripe/webhook'
require 'brasil_pagamentos/gateways/efi'
require 'brasil_pagamentos/gateways/efi/api'
require 'brasil_pagamentos/gateways/efi/pix'
require 'brasil_pagamentos/gateways/efi/charges'
require 'brasil_pagamentos/gateways/efi/webhook'
require 'brasil_pagamentos/gateways/efi/mapping'
require 'brasil_pagamentos/gateways/fake'
require 'brasil_pagamentos/engine'

# Pagamentos Pix e cartao, independentes de gateway (Mercado Pago por padrao).
#
#   pagamento = BrasilPagamentos.pix(amount: 99.90, payer: { email: 'a@b.com' }, payable: pedido)
#   pagamento.pix_qr_code   # copia e cola
#
#   BrasilPagamentos.on(:approved) { |pagamento| PedidoPagoJob.perform_later(pagamento.payable) }
module BrasilPagamentos
  # Gateway usado quando nenhum e informado.
  mattr_accessor :default_gateway, default: :mercado_pago
  # Opcoes de cada gateway (passadas ao construtor):
  #   BrasilPagamentos.gateways[:mercado_pago] = { access_token: '...', webhook_secret: '...' }
  mattr_accessor :gateways, default: {}
  # Ordem de tentativa por tipo quando o gateway nao e informado (fallback):
  #   BrasilPagamentos.fallbacks = { pix: %i[mercado_pago efi], card: %i[mercado_pago stripe] }
  # Sem entrada para o tipo, usa so o default_gateway.
  mattr_accessor :fallbacks, default: {}
  mattr_accessor :currency, default: 'BRL'
  # Fila do job que processa os webhooks.
  mattr_accessor :queue, default: :default

  @registry = { mercado_pago: Gateways::MercadoPago, stripe: Gateways::Stripe, efi: Gateways::Efi,
                fake: Gateways::Fake }

  class << self
    def configure
      yield self
    end

    # Registra um gateway novo (subclasse de BrasilPagamentos::Gateways::Base).
    def register_gateway(name, klass)
      @registry[name.to_sym] = klass
    end

    def gateway_registered?(name)
      @registry.key?(name.to_s.to_sym)
    end

    def gateway_names
      @registry.keys.map(&:to_s)
    end

    # Gateways a tentar, em ordem, para :pix ou :card.
    def gateways_for(kind, explicit = nil)
      names = explicit ? [explicit] : Array(fallbacks[kind.to_sym]).presence || [default_gateway]
      names.map(&:to_s)
    end

    def gateway(name = default_gateway)
      name = name.to_s.to_sym
      klass = @registry.fetch(name) { raise UnknownGateway, "gateway desconhecido: #{name}" }
      klass.new(**gateways.fetch(name, {}))
    end

    # --- Atalhos ---------------------------------------------------------------
    # Ver BrasilPagamentos::Payment.create_pix! / create_card!.
    def pix(...) = Payment.create_pix!(...)
    def card(...) = Payment.create_card!(...)

    # Assina mudancas de status (depois do commit):
    #   :status_changed ou um status (:approved, :failed, :refunded...)
    def on(event, &)
      ActiveSupport::Notifications.subscribe("#{event}.brasil_pagamentos") { |notification| yield(notification.payload[:payment]) }
    end

    # 99.9 / "99.90" / BigDecimal -> 9990
    def to_cents(amount)
      (BigDecimal(amount.to_s) * 100).round(0).to_i
    end
  end
end
