# frozen_string_literal: true

module BrasilPagamentos
  # HTTP dos adapters (Net::HTTP): JSON ou form, mTLS opcional.
  # Falhas de rede viram GatewayError; nao-2xx voltam em Result para o
  # adapter interpretar o corpo de erro do seu gateway.
  class HttpClient
    Result = Data.define(:status, :body) do
      def success? = status.between?(200, 299)
    end

    # Nao conectou: o gateway nao recebeu o pedido.
    UNSENT_ERRORS = [Net::OpenTimeout, SocketError, Errno::ECONNREFUSED, Errno::EHOSTUNREACH,
                     Errno::ENETUNREACH, OpenSSL::SSL::SSLError].freeze
    NETWORK_ERRORS = [Timeout::Error, IOError, SystemCallError].freeze

    VERBS = { get: Net::HTTP::Get, post: Net::HTTP::Post, put: Net::HTTP::Put, patch: Net::HTTP::Patch,
              delete: Net::HTTP::Delete }.freeze

    def initialize(base_url:, timeout: 20, certificate: nil, private_key: nil)
      @base_url = base_url
      @timeout = timeout
      @certificate = certificate
      @private_key = private_key
    end

    def request(verb, path, json: nil, form: nil, headers: {})
      uri = URI.join(@base_url, path)
      response = perform(uri, build(VERBS.fetch(verb), uri, json, form, headers))
      Result.new(status: response.code.to_i, body: parse(response))
    end

    private

    def perform(uri, request)
      connection(uri).request(request)
    rescue *UNSENT_ERRORS => e
      raise GatewayError.new("#{uri.host} inacessivel: #{e.class}: #{e.message}", unprocessed: true)
    rescue *NETWORK_ERRORS => e
      raise GatewayError, "#{uri.host} sem resposta: #{e.class}: #{e.message}"
    end

    def connection(uri)
      Net::HTTP.new(uri.host, uri.port).tap do |http|
        http.use_ssl = uri.scheme == 'https'
        http.open_timeout = @timeout
        http.read_timeout = @timeout
        http.cert = @certificate if @certificate
        http.key = @private_key if @private_key
      end
    end

    def build(klass, uri, json, form, headers)
      klass.new(uri).tap do |request|
        request['Accept'] = 'application/json'
        if json
          request['Content-Type'] = 'application/json'
          request.body = JSON.generate(json)
        elsif form
          request['Content-Type'] = 'application/x-www-form-urlencoded'
          request.body = Rack::Utils.build_nested_query(form)
        end
        headers.each { |name, value| request[name] = value }
      end
    end

    def parse(response)
      body = response.body.to_s
      return {} if body.strip.empty?

      JSON.parse(body)
    rescue JSON::ParserError
      raise GatewayError.new("Resposta invalida (HTTP #{response.code})", status: response.code.to_i)
    end
  end
end
