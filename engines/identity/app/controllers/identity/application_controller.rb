# frozen_string_literal: true

module Identity
  # Herda do controller base da API do app (Identity.parent_controller) para
  # reaproveitar autenticacao, formato das respostas e tratamento de erros.
  #
  # A engine nao depende de Pundit: cada action ja limita os dados ao
  # usuario logado. Por isso desliga o verify_authorized, se existir.
  class ApplicationController < Identity.parent_controller.constantize
    skip_after_action :verify_authorized, raise: false

    private

    def render_invalid(attribute)
      render_problem(:unprocessable_content,
                     errors: { attribute => [{ code: 'invalid', message: I18n.t('errors.messages.invalid') }] })
    end

    def too_many_requests
      render_problem(:too_many_requests)
    end
  end
end
