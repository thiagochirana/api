# frozen_string_literal: true

# Producao: uma linha JSON por request (facil de filtrar em qualquer agregador).
Rails.application.configure do
  config.lograge.enabled = Rails.env.production?
  config.lograge.base_controller_class = 'ActionController::API'
  config.lograge.formatter = Lograge::Formatters::Json.new
  config.lograge.custom_payload do |controller|
    { request_id: controller.request.request_id, user_id: Current.user&.id }
  end
  config.lograge.custom_options = lambda do |event|
    { params: event.payload[:params].except('controller', 'action', 'format') }
  end
end
