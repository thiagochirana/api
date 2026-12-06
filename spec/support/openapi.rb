# frozen_string_literal: true

# OPENAPI=1 bin/rspec spec/requests  ->  gera/atualiza doc/openapi.yaml
if ENV['OPENAPI']
  require 'rspec/openapi'

  RSpec::OpenAPI.path = 'doc/openapi.yaml'
  RSpec::OpenAPI.title = 'Backend API'
  RSpec::OpenAPI.application_version = 'v1'
  RSpec::OpenAPI.info = { description: 'Gerado a partir dos request specs (OPENAPI=1 bin/rspec spec/requests).' }
  RSpec::OpenAPI.request_headers = %w[Authorization Accept-Language]
  RSpec::OpenAPI.response_headers = %w[link current-page page-limit total-count total-pages]
  RSpec::OpenAPI.example_types = %i[request]
  RSpec::OpenAPI.security_schemes = { 'BearerAuth' => { type: 'http', scheme: 'bearer' } }
end
