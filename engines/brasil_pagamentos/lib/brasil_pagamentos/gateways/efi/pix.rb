# frozen_string_literal: true

module BrasilPagamentos
  module Gateways
    class Efi < Base
      # API Pix da Efi (padrao do Banco Central). Exige certificado (mTLS) em
      # todas as chamadas.
      # https://dev.efipay.com.br/docs/api-pix/cobrancas-imediatas
      class Pix
        URLS = { production: 'https://pix.api.efipay.com.br', sandbox: 'https://pix-h.api.efipay.com.br' }.freeze

        def initialize(client_id:, client_secret:, certificate:, certificate_password:, sandbox:, timeout:)
          if certificate.blank?
            raise ConfigurationError,
                  'Efi Pix sem certificado (BrasilPagamentos.gateways[:efi][:certificate])'
          end

          cert, key = Certificate.load(certificate, certificate_password)
          @api = Api.new(client_id:, client_secret:, base_url: URLS.fetch(sandbox ? :sandbox : :production),
                         token_path: '/oauth/token', timeout:, certificate: cert, private_key: key)
        end

        def create(txid, body) = @api.request(:put, "/v2/cob/#{txid}", json: body)
        def find(txid) = @api.request(:get, "/v2/cob/#{txid}")
        def qrcode(location_id) = @api.request(:get, "/v2/loc/#{location_id}/qrcode")

        def cancel(txid)
          @api.request(:patch, "/v2/cob/#{txid}", json: { status: 'REMOVIDA_PELO_USUARIO_RECEBEDOR' })
        end

        # e2e_id: endToEndId do Pix recebido; id: escolhido por nos (idempotente).
        def refund(e2e_id, id, amount)
          @api.request(:put, "/v2/pix/#{e2e_id}/devolucao/#{id}", json: { valor: amount })
        end

        # Sem mTLS no nosso lado (TLS termina no proxy da plataforma): a
        # autenticidade vem do hmac na URL + lista de IPs.
        def register_webhook(pix_key, url)
          @api.request(:put, "/v2/webhook/#{ERB::Util.url_encode(pix_key)}",
                       json: { webhookUrl: url }, headers: { 'x-skip-mtls-checking' => 'true' })
        end
      end

      # Certificado da Efi: caminho para .p12/.pem ou o conteudo em base64
      # (pratico em variavel de ambiente).
      module Certificate
        module_function

        def load(value, password)
          raw = File.file?(value.to_s) ? File.binread(value) : Base64.decode64(value)
          return [OpenSSL::X509::Certificate.new(raw), OpenSSL::PKey.read(raw)] if raw.include?('-----BEGIN')

          p12 = OpenSSL::PKCS12.new(raw, password.to_s)
          [p12.certificate, p12.key]
        rescue OpenSSL::OpenSSLError, ArgumentError => e
          raise ConfigurationError, "certificado da Efi invalido: #{e.message}"
        end
      end
    end
  end
end
