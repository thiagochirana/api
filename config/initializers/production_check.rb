# frozen_string_literal: true

# Em producao, o app nao sobe sem a configuracao essencial: melhor falhar no
# deploy do que no primeiro login (e-mail cifrado), no primeiro link de
# e-mail ou com hosts liberados.
#
# SKIP_PRODUCTION_CHECK=1 pula a verificacao (ex.: rodar uma task no build).
if Rails.env.production? && ENV['SKIP_PRODUCTION_CHECK'].blank?
  Rails.application.config.after_initialize do
    required = %w[DATABASE_URL REDIS_URL APP_HOST APP_HOSTS FRONTEND_URL MAILTRAP_API_KEY]
    missing = required.select { ENV[it].blank? }

    # Chaves do Active Record Encryption: por variavel de ambiente ou credentials.
    encryption_keys = begin
      config = ActiveRecord::Encryption.config
      [config.primary_key, config.deterministic_key, config.key_derivation_salt].all?(&:present?)
    rescue ActiveRecord::Encryption::Errors::Configuration
      false
    end
    missing << 'ACTIVE_RECORD_ENCRYPTION_*' unless encryption_keys

    next if missing.empty?

    raise "Configuracao de producao incompleta, defina: #{missing.join(', ')} (ver .env.example)"
  end
end
