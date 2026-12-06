# frozen_string_literal: true

Rails.application.configure do
  config.enable_reloading = false
  config.eager_load = ENV['CI'].present?

  # false: os testes recebem as mesmas respostas de erro que producao.
  config.consider_all_requests_local = false
  config.cache_store = :null_store

  # Excecoes resgataveis viram resposta HTTP (como em producao), as demais sobem.
  config.action_dispatch.show_exceptions = :rescuable

  config.active_storage.service = :test

  config.action_mailer.delivery_method = :test
  config.action_mailer.default_url_options = { host: 'example.com' }

  config.active_job.queue_adapter = :test

  config.active_support.deprecation = :raise
  config.action_controller.raise_on_missing_callback_actions = true

  # Chaves fixas, so para test (em producao vem de credentials ou ENV).
  config.active_record.encryption.primary_key = 'test-primary-key-not-secret'
  config.active_record.encryption.deterministic_key = 'test-deterministic-key-not-secret'
  config.active_record.encryption.key_derivation_salt = 'test-key-derivation-salt-not-secret'

  config.active_record.strict_loading_by_default = true
  config.active_record.strict_loading_mode = :n_plus_one_only
  config.active_record.action_on_strict_loading_violation = :raise
end
