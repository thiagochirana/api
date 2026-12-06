# frozen_string_literal: true

# GET /up: usado pelo load balancer / plataforma de deploy.
# Responde 200 se o app subiu e o banco responde; 503 caso contrario.
class HealthController < ActionController::API
  def show
    ActiveRecord::Base.connection.select_value('SELECT 1')
    render json: { status: 'ok' }
  rescue StandardError => e
    Rails.error.report(e, handled: true)
    render json: { status: 'unavailable' }, status: :service_unavailable
  end
end
