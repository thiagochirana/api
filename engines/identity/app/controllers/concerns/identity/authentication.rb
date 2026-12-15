# frozen_string_literal: true

module Identity
  # Autenticacao por token opaco: Authorization: Bearer <token>.
  #
  # Inclua no controller base da API. Toda action passa a exigir
  # autenticacao; os macros abaixo ajustam isso por controller:
  #
  #   allow_unauthenticated_access only: :create  # libera sem token
  #   require_confirmed_email only: :create       # exige e-mail confirmado
  #   require_two_factor only: :destroy           # exige 2FA recente (se o usuario usa 2FA)
  #
  # Quem tem 2FA ativo recebe no login uma sessao pendente: ela so acessa a
  # API depois de validar um codigo (POST /two_factor_verification). As
  # actions que precisam funcionar antes disso usam allow_pending_two_factor.
  module Authentication
    extend ActiveSupport::Concern
    include ActionController::HttpAuthentication::Token::ControllerMethods

    included do
      before_action :require_authentication
      before_action :require_two_factor_login
    end

    class_methods do
      def allow_unauthenticated_access(**)
        skip_before_action(:require_authentication, **)
        skip_before_action(:require_two_factor_login, **)
      end

      # Libera a action para sessoes que ainda nao validaram o 2FA do login
      # (validar o codigo, sair).
      def allow_pending_two_factor(**)
        skip_before_action(:require_two_factor_login, **)
      end

      def require_confirmed_email(**)
        before_action(:require_email_confirmation, **)
      end

      # O 2FA e opcional: quem nao ativou passa direto. Quem ativou precisa
      # ter validado um codigo nesta sessao (POST /two_factor_verification)
      # ha menos de Identity.two_factor_verification_ttl.
      def require_two_factor(**)
        before_action(:require_two_factor_verification, **)
      end

      # Chave para rate_limit por e-mail (barra ataques distribuidos em varios
      # IPs contra uma conta). SHA-256: o e-mail nao fica em claro no cache.
      #   rate_limit to: 10, within: 15.minutes, by: email_rate_limit_key(:session)
      def email_rate_limit_key(scope)
        lambda do
          email = params.dig(scope, :email).to_s.strip.downcase
          email.present? ? OpenSSL::Digest::SHA256.hexdigest(email) : 'blank'
        end
      end
    end

    private

    def require_authentication
      resume_session || request_authentication
    end

    def resume_session
      Identity::Current.session ||= authenticate_with_http_token do |token, _options|
        Identity::Session.authenticate_by_token(token)
      end
    end

    def request_authentication
      response.headers['WWW-Authenticate'] = 'Bearer realm="api"'
      render_problem(:unauthorized)
    end

    def require_two_factor_login
      return unless Identity::Current.session&.two_factor_pending?

      render_problem(:forbidden, detail: I18n.t('identity.errors.two_factor_required'), code: 'two_factor_required')
    end

    def require_email_confirmation
      return if Identity::Current.user.email_confirmed?

      render_problem(:forbidden, detail: I18n.t('identity.errors.email_not_confirmed'), code: 'email_not_confirmed')
    end

    def require_two_factor_verification
      return unless Identity::Current.user.two_factor_enabled?
      return if Identity::Current.session.two_factor_verified?

      render_problem(:forbidden, detail: I18n.t('identity.errors.two_factor_required'), code: 'two_factor_required')
    end

    def start_new_session_for(user)
      user.sessions.create!(user_agent: request.user_agent, ip_address: request.remote_ip).tap do |session|
        Identity::Current.session = session
      end
    end
  end
end
