# frozen_string_literal: true

# exceptions_app (config/application.rb): responde rotas inexistentes e
# excecoes nao tratadas no mesmo formato problem+json dos erros tratados.
class ErrorsController < ActionController::API
  include Localization
  include ProblemRendering

  def show
    status = request.path_info.delete_prefix('/').to_i
    status = 500 unless status.between?(400, 599)

    render_problem(status)
  end
end
