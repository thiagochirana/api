# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'POST /api/v1/users' do
  let(:params) { { user: { name: 'Fulano', email: 'fulano@example.com', password: 'password123' } } }

  context 'com dados validos' do
    it 'cria o usuario' do
      expect { post '/api/v1/users', params:, as: :json }.to change(User, :count).by(1)

      expect(response).to have_http_status(:created)
      expect(json[:data]).to include(name: 'Fulano', email: 'fulano@example.com')
      expect(json[:data]).not_to have_key(:password_digest)
    end

    it 'envia o e-mail de confirmacao' do
      expect { post '/api/v1/users', params:, as: :json }.to have_enqueued_mail(Identity::Mailer, :email_confirmation)
      expect(json[:data]).to include(email_confirmed_at: nil, two_factor_enabled: false)
    end
  end

  context 'com dados invalidos' do
    before do
      create(:user, email: 'fulano@example.com')
      post '/api/v1/users', params: { user: { name: '', email: 'fulano@example.com', password: '123' } }, as: :json
    end

    it_behaves_like 'a problem response', :unprocessable_content

    it 'lista os erros por campo' do
      expect(json[:errors].keys).to contain_exactly(:name, :email, :password)
      expect(json[:errors][:email]).to contain_exactly(include(code: 'taken'))
    end
  end

  context 'sem a chave raiz' do
    before { post '/api/v1/users', params: { name: 'Fulano' }, as: :json }

    it_behaves_like 'a problem response', :bad_request

    it 'informa o parametro que falta' do
      expect(json[:detail]).to include('user')
    end
  end

  context 'com parametro nao permitido' do
    it 'ignora o parametro (nao ha atribuicao em massa)' do
      post '/api/v1/users', params: { user: params[:user].merge(id: 999_999) }, as: :json

      expect(response).to have_http_status(:created)
      expect(json[:data][:id]).not_to eq(999_999)
    end
  end
end
