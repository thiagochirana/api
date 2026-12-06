# frozen_string_literal: true

module BrasilPagamentos
  class Error < StandardError; end

  # Gateway sem credencial, nome desconhecido etc.
  class ConfigurationError < Error; end
  class UnknownGateway < ConfigurationError; end

  # O gateway nao oferece a operacao pedida (ex.: parcelamento). No fallback,
  # passa para o proximo gateway.
  class UnsupportedOperation < Error; end

  # Webhook com assinatura ausente ou invalida.
  class InvalidSignature < Error; end

  # Falha na chamada ao gateway.
  #   rejected?    -> o gateway recusou o pedido (4xx): dados invalidos, token de
  #                   cartao usado etc. Repetir igual nao adianta.
  #   unprocessed? -> o pedido com certeza nao foi processado (nao conectou,
  #                   429, 503): seguro tentar em outro gateway, ate com cartao.
  #   senao        -> falha temporaria ambigua (timeout de leitura, 5xx): pode
  #                   ter sido processado.
  class GatewayError < Error
    UNPROCESSED_STATUSES = [429, 503].freeze

    attr_reader :status, :code, :body

    def initialize(message = nil, status: nil, code: nil, body: nil, unprocessed: false)
      @status = status
      @code = code
      @body = body
      @unprocessed = unprocessed
      super(message || "Gateway respondeu #{status}#{" (#{code})" if code}")
    end

    def rejected?
      status.present? && status.between?(400, 499) && status != 429
    end

    def unprocessed?
      @unprocessed || UNPROCESSED_STATUSES.include?(status)
    end
  end
end
