# frozen_string_literal: true

require_relative 'lib/ledger/version'

Gem::Specification.new do |spec|
  spec.name = 'ledger'
  spec.version = Ledger::VERSION
  spec.authors = ['API']
  spec.summary = 'Livro contabil em partidas dobradas para Rails: plano de contas em arvore, fechamento, DRE e balanco.'
  spec.required_ruby_version = '>= 4.0'
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir['{app,config,db,lib}/**/*', 'README.md']

  spec.add_dependency 'money-rails', '~> 3.0'
  spec.add_dependency 'rails', '>= 8.1'
end
