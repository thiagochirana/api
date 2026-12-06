# frozen_string_literal: true

# Traduz excecoes esperadas em respostas HTTP. O que nao estiver aqui sobe
# ate o exceptions_app (ErrorsController) e vira 500, ja reportado pelo
# Rails.error / Sentry.
module ErrorHandling
  extend ActiveSupport::Concern
  include ProblemRendering

  included do
    rescue_from ActionController::ParameterMissing,
                ActionDispatch::Http::Parameters::ParseError do |error|
      render_problem(:bad_request, detail: bad_request_detail(error))
    end

    rescue_from ActiveRecord::RecordNotFound do
      render_problem(:not_found)
    end

    rescue_from ActiveRecord::RecordInvalid do |error|
      render_validation_errors(error.record)
    end

    rescue_from Pundit::NotAuthorizedError do
      render_problem(:forbidden)
    end
  end

  private

  def render_validation_errors(record)
    errors = record.errors.group_by_attribute.transform_values do |attribute_errors|
      attribute_errors.map { |error| { code: error.type, message: error.message } }
    end

    render_problem(:unprocessable_content, errors:)
  end

  def bad_request_detail(error)
    return unless error.is_a?(ActionController::ParameterMissing)

    "#{I18n.t('api.errors.bad_request')} (#{error.param})"
  end
end
