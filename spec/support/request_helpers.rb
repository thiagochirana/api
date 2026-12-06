# frozen_string_literal: true

module RequestHelpers
  # Corpo da resposta JSON com chaves simbolizadas.
  def json
    response.parsed_body.deep_symbolize_keys
  end
end

RSpec.configure do |config|
  config.include RequestHelpers, type: :request
end
