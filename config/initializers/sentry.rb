# frozen_string_literal: true

# Ativo somente quando SENTRY_DSN estiver definido.
if ENV['SENTRY_DSN'].present?
  Sentry.init do |config|
    config.dsn = ENV.fetch('SENTRY_DSN')
    config.environment = ENV.fetch('SENTRY_ENVIRONMENT', Rails.env)
    config.release = ENV['RAILWAY_GIT_COMMIT_SHA'] || ENV.fetch('GIT_SHA', nil)
    config.breadcrumbs_logger = %i[active_support_logger http_logger]
    config.send_default_pii = false
    config.traces_sample_rate = ENV.fetch('SENTRY_TRACES_SAMPLE_RATE', 0.0).to_f
  end
end
