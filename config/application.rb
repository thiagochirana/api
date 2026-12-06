# frozen_string_literal: true

require_relative 'boot'

require 'rails'
# Carrega so os frameworks usados por uma API. Action Cable, Action Text e
# Action Mailbox ficam de fora: adicione o require aqui se um dia precisar.
require 'active_model/railtie'
require 'active_job/railtie'
require 'active_record/railtie'
require 'active_storage/engine'
require 'action_controller/railtie'
require 'action_mailer/railtie'
require 'action_view/railtie' # necessario para os templates de e-mail

Bundler.require(*Rails.groups)

module Backend
  class Application < Rails::Application
    config.load_defaults 8.1

    config.autoload_lib(ignore: %w[assets tasks])

    config.api_only = true

    # --- Localizacao ---------------------------------------------------------
    config.time_zone = 'Brasilia'
    config.i18n.available_locales = %i[pt-BR en]
    config.i18n.default_locale = :'pt-BR'
    config.i18n.fallbacks = [:en]

    # --- Erros ---------------------------------------------------------------
    # Excecoes nao tratadas (e rotas inexistentes) tambem respondem em
    # application/problem+json, no mesmo formato dos erros tratados.
    config.exceptions_app = ->(env) { ErrorsController.action(:show).call(env) }

    # --- Active Record Encryption -------------------------------------------
    # Cifra dados pessoais e de pagamento (encrypts). Chaves via credentials (active_record_encryption.*)
    # ou variaveis de ambiente (geradas com bin/rails db:encryption:init).
    %w[primary_key deterministic_key key_derivation_salt].each do |key|
      value = ENV.fetch("ACTIVE_RECORD_ENCRYPTION_#{key.upcase}", nil)
      config.active_record.encryption.public_send(:"#{key}=", value) if value
    end

    # --- Jobs ----------------------------------------------------------------
    config.active_job.queue_adapter = :sidekiq

    # --- Geradores -----------------------------------------------------------
    config.generators do |g|
      g.test_framework :rspec, fixtures: false, view_specs: false, helper_specs: false, routing_specs: false
      g.factory_bot dir: 'spec/factories'
      g.orm :active_record
      g.helper false
      g.assets false
    end
  end
end
