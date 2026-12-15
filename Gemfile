# frozen_string_literal: true

source 'https://rubygems.org'

ruby file: '.ruby-version'

# --- Core -----------------------------------------------------------------
gem 'bootsnap', require: false
gem 'pg', '~> 1.1'
gem 'puma', '>= 5.0'
gem 'rails', '~> 8.1.4'
gem 'tzinfo-data', platforms: %i[windows jruby]

# --- Engines internas (engines/) --------------------------------------------
gem 'brasil_pagamentos', path: 'engines/brasil_pagamentos' # pagamentos Pix/cartao + webhooks (Mercado Pago)
gem 'identity', path: 'engines/identity' # autenticacao (sessoes, senha, e-mail, 2FA)
gem 'ledger', path: 'engines/ledger' # livro contabil (partidas dobradas, plano de contas, DRE, balanco)

# --- API ------------------------------------------------------------------
gem 'alba', '~> 4.0' # serializacao JSON (app/serializers)
gem 'argon2', '~> 2.3' # hash de senhas e codigos de recuperacao (Argon2id)
gem 'money-rails', '~> 3.0'    # valores em Money (centavos + moeda); usada pela engine ledger
gem 'pagy', '~> 43.0'          # paginacao
gem 'pundit', '~> 2.5'         # autorizacao (app/policies)
gem 'rack-cors', '~> 3.0'      # CORS (config/initializers/cors.rb)
gem 'rails-i18n', '~> 8.1'     # traducoes pt-BR do Rails

# --- Jobs / cache ---------------------------------------------------------
gem 'redis', '~> 5.4' # Rails.cache em producao (redis_cache_store)
gem 'sidekiq', '~> 8.1'
gem 'sidekiq-cron', '~> 2.4'

# --- Observabilidade ------------------------------------------------------
gem 'lograge', '~> 0.16'       # uma linha JSON por request em producao
gem 'sentry-rails', '~> 7.3'   # ativo so quando SENTRY_DSN estiver definido

# --- Arquivos (Active Storage) --------------------------------------------
gem 'active_storage_validations', '~> 4.1' # tamanho/formato/quantidade de anexos
gem 'aws-sdk-s3', '~> 1.236', require: false
gem 'image_processing', '~> 2.3' # variantes de imagem; 2.x exige o processador explicito:
gem 'ruby-vips', '~> 2.2', require: false # libvips (Dockerfile); o Active Storage carrega quando precisa

# --- Dominio (especifico deste projeto; nao faz parte da base) ------------
gem 'cpf_cnpj'
gem 'csv', '~> 3.3'
gem 'kontact'
gem 'mailtrap'
gem 'rqrcode', '~> 3.2'

group :development, :test do
  gem 'brakeman', require: false
  gem 'bundler-audit', require: false
  gem 'debug', platforms: %i[mri windows], require: 'debug/prelude'
  gem 'factory_bot_rails', '~> 6.5'
  gem 'faker', '~> 3.8'
  gem 'rspec-rails', '~> 8.1'

  gem 'rubocop', require: false
  gem 'rubocop-factory_bot', require: false
  gem 'rubocop-performance', require: false
  gem 'rubocop-rails', require: false
  gem 'rubocop-rspec', require: false
  gem 'rubocop-rspec_rails', require: false
end

# Carrega o .env (so em development; test e producao nao leem o arquivo).
group :development do
  gem 'dotenv', '~> 3.1'
end

group :test do
  gem 'rspec-openapi', '~> 0.37' # OPENAPI=1 bundle exec rspec -> doc/openapi.yaml
  gem 'shoulda-matchers', '~> 8.0'
  gem 'simplecov', require: false
  gem 'webmock', '~> 5.1'
end
