# frozen_string_literal: true

module Identity
  # Os links apontam para telas do front (Identity.password_reset_url /
  # email_confirmation_url), que concluem o fluxo chamando a API.
  class Mailer < Identity.parent_mailer.constantize
    around_action :with_locale

    def email_confirmation
      @user = params[:user]
      @url = Identity.email_confirmation_url.call(@user.generate_token_for(:email_confirmation))
      @expires_in = Identity.email_confirmation_ttl

      mail to: @user.email, subject: t('.subject')
    end

    def password_reset
      @user = params[:user]
      @url = Identity.password_reset_url.call(@user.password_reset_token)
      @expires_in = Identity.password_reset_ttl

      mail to: @user.email, subject: t('.subject')
    end

    private

    # O e-mail sai no idioma da requisicao que o disparou.
    def with_locale(&)
      I18n.with_locale(params[:locale] || I18n.default_locale, &)
    end
  end
end
