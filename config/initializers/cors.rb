# frozen_string_literal: true

# CORS_ORIGINS="https://app.exemplo.com,https://admin.exemplo.com"
# Em development, sem a variavel, libera o front local.
origins = ENV.fetch('CORS_ORIGINS') { Rails.env.development? ? 'http://localhost:5173,http://localhost:3001' : '' }
             .split(',').map(&:strip).compact_blank

if origins.any?
  Rails.application.config.middleware.insert_before 0, Rack::Cors do
    allow do
      origins(*origins)

      resource '/api/*',
               headers: :any,
               methods: %i[get post put patch delete options head],
               expose: %w[link current-page page-limit total-count total-pages x-request-id],
               max_age: 600
    end
  end
end
