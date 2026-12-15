# frozen_string_literal: true

require 'active_support/core_ext/integer/time'

Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = true
  config.consider_all_requests_local = false

  # --- HTTPS ---------------------------------------------------------------
  # O TLS termina no proxy da plataforma (Railway, load balancer etc.).
  config.assume_ssl = true
  config.force_ssl = true
  config.ssl_options = { redirect: { exclude: ->(request) { request.path == '/up' } } }

  # --- Hosts ---------------------------------------------------------------
  # APP_HOSTS="api.exemplo.com,outro.exemplo.com". Sem a variavel, nao restringe.
  if ENV['APP_HOSTS'].present?
    config.hosts = ENV['APP_HOSTS'].split(',').map(&:strip)
    config.host_authorization = { exclude: ->(request) { request.path == '/up' } }
  end

  # --- IP do cliente -------------------------------------------------------
  # request.remote_ip (limites por IP, lista de IPs da Efi, sessoes) pula os
  # proxies confiaveis do X-Forwarded-For. O Rails ja confia nas redes privadas;
  # se o proxy da plataforma usar IP publico, liste-o aqui:
  # TRUSTED_PROXIES="203.0.113.0/24,198.51.100.7"
  if ENV['TRUSTED_PROXIES'].present?
    config.action_dispatch.trusted_proxies = ActionDispatch::RemoteIp::TRUSTED_PROXIES +
                                             ENV['TRUSTED_PROXIES'].split(',').map { IPAddr.new(it.strip) }
  end

  # --- Logs ----------------------------------------------------------------
  config.log_tags = [:request_id]
  config.logger = ActiveSupport::TaggedLogging.logger($stdout)
  config.log_level = ENV.fetch('RAILS_LOG_LEVEL', 'info')
  config.silence_healthcheck_path = '/up'
  config.active_support.report_deprecations = false

  # --- Cache e jobs --------------------------------------------------------
  config.cache_store = :redis_cache_store, { url: ENV.fetch('REDIS_URL', 'redis://localhost:6379/0') }

  # --- Arquivos ------------------------------------------------------------
  config.active_storage.service = :amazon

  # --- E-mail --------------------------------------------------------------
  config.action_mailer.delivery_method = :mailtrap
  config.action_mailer.mailtrap_settings = { api_key: ENV.fetch('MAILTRAP_API_KEY', nil) }
  config.action_mailer.default_url_options = { host: ENV.fetch('APP_HOST', 'localhost'), protocol: 'https' }

  # --- I18n / Active Record ------------------------------------------------
  config.i18n.fallbacks = true
  config.active_record.dump_schema_after_migration = false
  config.active_record.attributes_for_inspect = [:id]
end
