# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Erros globais' do
  describe 'rota inexistente' do
    before { get '/api/v1/nao-existe' }

    it_behaves_like 'a problem response', :not_found

    it 'informa o caminho original e o request id' do
      expect(json).to include(instance: '/api/v1/nao-existe', request_id: response.headers['X-Request-Id'])
    end
  end

  describe 'JSON invalido no corpo', openapi: false do
    before do
      post '/api/v1/sessions', params: '{"session": ', headers: { 'Content-Type' => 'application/json' }
    end

    it_behaves_like 'a problem response', :bad_request
  end

  describe 'idioma' do
    it 'responde em pt-BR por padrao' do
      get '/api/v1/me'

      expect(response.headers['Content-Language']).to eq('pt-BR')
      expect(json[:detail]).to eq(I18n.t('api.errors.unauthorized', locale: :'pt-BR'))
    end

    it 'respeita o Accept-Language' do
      get '/api/v1/me', headers: { 'Accept-Language' => 'en-US,en;q=0.9' }

      expect(response.headers['Content-Language']).to eq('en')
      expect(json[:detail]).to eq(I18n.t('api.errors.unauthorized', locale: :en))
    end

    it 'cai no padrao para idioma nao suportado' do
      get '/api/v1/me', headers: { 'Accept-Language' => 'fr-FR' }

      expect(response.headers['Content-Language']).to eq('pt-BR')
    end
  end
end
