# frozen_string_literal: true

require_relative 'lib/identity/version'

Gem::Specification.new do |spec|
  spec.name = 'identity'
  spec.version = Identity::VERSION
  spec.authors = ['Eupresa']
  spec.summary = 'Autenticacao para APIs Rails: sessoes por token, confirmacao de e-mail, ' \
                 'recuperacao de senha e 2FA (TOTP).'
  spec.required_ruby_version = '>= 4.0'
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir['{app,config,db,lib}/**/*', 'README.md']

  spec.add_dependency 'alba', '>= 3.0'
  spec.add_dependency 'argon2', '~> 2.3'
  spec.add_dependency 'rails', '>= 8.1'
  spec.add_dependency 'rotp', '~> 6.3'
end
