# frozen_string_literal: true

# Formato unico das respostas de sucesso:
#
#   recurso:  { "data": { ... } }
#   lista:    { "data": [ ... ], "meta": { "pagination": { ... } } }
#
# Listas sao sempre paginadas (?page=2&limit=50). Os mesmos dados de
# paginacao tambem vao nos headers (link, current-page, total-count...).
module Rendering
  extend ActiveSupport::Concern
  include Pagy::Method

  private

  def render_resource(resource, serializer:, status: :ok, params: {})
    render json: { data: serializer.new(resource, params:).serializable_hash }, status:
  end

  def render_collection(scope, serializer:, params: {})
    pagy, records = pagy(:offset, scope)
    response.headers.merge!(pagy.headers_hash)

    render json: {
      data: serializer.new(records, params:).serializable_hash,
      meta: { pagination: pagination_meta(pagy) }
    }
  end

  def pagination_meta(pagy)
    {
      page: pagy.page,
      limit: pagy.limit,
      count: pagy.count,
      pages: pagy.pages,
      next: pagy.next,
      previous: pagy.previous
    }
  end
end
