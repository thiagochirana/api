# frozen_string_literal: true

# Montada pelo app, ex.: mount BrasilPagamentos::Engine, at: '/payments'
BrasilPagamentos::Engine.routes.draw do
  # Alguns gateways acrescentam sufixos a URL cadastrada (Efi: /pix).
  post 'webhooks/:gateway(/*path)', to: 'webhooks#create', as: :webhook, format: false
end
