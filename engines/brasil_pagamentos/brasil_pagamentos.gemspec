# frozen_string_literal: true

require_relative 'lib/brasil_pagamentos/version'

Gem::Specification.new do |spec|
  spec.name = 'brasil_pagamentos'
  spec.version = BrasilPagamentos::VERSION
  spec.authors = ['Eupresa']
  spec.summary = 'Pagamentos Pix e cartao para Rails, independentes de gateway (Mercado Pago por padrao), ' \
                 'com recebimento de webhooks.'
  spec.required_ruby_version = '>= 4.0'
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir['{app,config,db,lib}/**/*', 'README.md']

  # So Rails: o HTTP com os gateways usa Net::HTTP (biblioteca padrao).
  spec.add_dependency 'rails', '>= 8.1'
end
