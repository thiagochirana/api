# frozen_string_literal: true

Rails.application.routes.draw do
  # Health check (load balancer / plataforma de deploy). Verifica o banco.
  get 'up' => 'health#show', as: :health_check

  namespace :api, defaults: { format: :json } do
    namespace :v1 do
      resources :users, only: :create
      resource :me, only: :show, controller: :me
    end
  end

  # Autenticacao (engine Identity): /api/v1/sessions, /api/v1/password, /api/v1/two_factor...
  mount Identity::Engine, at: '/api/v1'

  # Pagamentos (engine BrasilPagamentos): webhooks em /payments/webhooks/:gateway
  mount BrasilPagamentos::Engine, at: '/payments'
end
