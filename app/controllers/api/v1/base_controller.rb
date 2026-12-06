# frozen_string_literal: true

module Api
  module V1
    # Base de todos os endpoints da v1:
    # - limite de requisicoes por IP (antes de qualquer acesso ao banco)
    # - autenticacao obrigatoria (Bearer token, engine Identity)
    # - autorizacao obrigatoria: toda action precisa chamar `authorize`
    #   (ou `skip_authorization`), senao o teste da action falha
    class BaseController < ApplicationController
      rate_limit to: 300, within: 1.minute, with: -> { render_problem(:too_many_requests) }

      include Identity::Authentication
      include Pundit::Authorization
      include Rendering

      after_action :verify_authorized

      private

      def pundit_user
        Current.user
      end
    end
  end
end
