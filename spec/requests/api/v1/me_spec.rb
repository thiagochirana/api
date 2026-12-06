# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'GET /api/v1/me' do
  let(:user) { create(:user) }

  before { get '/api/v1/me', headers: }

  context 'autenticado' do
    let(:headers) { auth_headers(user) }

    it 'retorna o usuario logado' do
      expect(response).to have_http_status(:ok)
      expect(json[:data]).to include(id: user.id, email: user.email)
    end
  end

  it_behaves_like 'requires authentication'
end
