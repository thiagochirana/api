# frozen_string_literal: true

# Montada pelo app, ex.: mount Identity::Engine, at: '/api/v1'
Identity::Engine.routes.draw do
  defaults format: :json do
    resources :sessions, only: %i[index create destroy]

    resource :password, only: :update
    resource :password_reset, only: %i[create update]
    resource :email_confirmation, only: %i[create update]

    resource :two_factor, only: %i[create update destroy], controller: :two_factor
    resource :two_factor_verification, only: :create
  end
end
