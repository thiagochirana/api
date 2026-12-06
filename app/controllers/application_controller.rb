# frozen_string_literal: true

# Base de todos os controllers. Nao exige autenticacao: isso fica em
# Api::V1::BaseController, para que health check e erros continuem publicos.
class ApplicationController < ActionController::API
  include Localization
  include ErrorHandling

  # O corpo da requisicao precisa trazer a chave raiz explicitamente
  # ({ "user": { ... } }). Sem "magica" de wrap_parameters.
  wrap_parameters false
end
