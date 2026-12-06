# frozen_string_literal: true

# Renderiza erros no formato RFC 9457 (application/problem+json):
#
#   {
#     "type": "about:blank",
#     "title": "Unprocessable Content",
#     "status": 422,
#     "detail": "Os dados enviados sao invalidos.",
#     "instance": "/api/v1/users",
#     "request_id": "3f0c...",
#     "errors": { "email": [{ "code": "taken", "message": "ja esta em uso" }] }
#   }
#
# "title" segue o texto padrao do status HTTP; "detail" e traduzido
# (config/locales/*.yml, chave api.errors.<status>).
module ProblemRendering
  extend ActiveSupport::Concern

  CONTENT_TYPE = 'application/problem+json'

  private

  # extensions: membros extras do RFC 9457, ex.: code: 'two_factor_required'.
  def render_problem(status, detail: nil, errors: nil, **extensions)
    code = Rack::Utils.status_code(status)
    key = Rack::Utils::SYMBOL_TO_STATUS_CODE.key(code)

    body = {
      type: 'about:blank',
      title: Rack::Utils::HTTP_STATUS_CODES.fetch(code, 'Error'),
      status: code,
      detail: detail || I18n.t(key, scope: 'api.errors', default: nil),
      instance: problem_instance,
      request_id: request.request_id
    }.merge(extensions).compact
    body[:errors] = errors if errors.present?

    render json: body, status: code, content_type: CONTENT_TYPE
  end

  def problem_instance
    request.get_header('action_dispatch.original_path') || request.path
  end
end
