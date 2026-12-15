# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'POST /api/v1/users' do
  let(:params) { { user: { name: 'Fulano', email: 'fulano@example.com', password: 'password123' } } }

  context 'com dados validos' do
    it 'cria o usuario e responde 202 sem corpo' do
      expect { post '/api/v1/users', params:, as: :json }.to change(User, :count).by(1)

      expect(response).to have_http_status(:accepted)
      expect(response.body).to be_empty
      expect(User.last).to have_attributes(name: 'Fulano', email_confirmed_at: nil)
    end

    it 'envia o e-mail de confirmacao' do
      expect { post '/api/v1/users', params:, as: :json }.to have_enqueued_mail(Identity::Mailer, :email_confirmation)
    end
  end

  context 'com e-mail ja cadastrado' do
    before { create(:user, email: 'fulano@example.com') }

    it 'responde igual a um cadastro novo (nao revela quem tem conta)' do
      expect { post '/api/v1/users', params:, as: :json }.not_to change(User, :count)

      expect(response).to have_http_status(:accepted)
      expect(response.body).to be_empty
    end

    it 'avisa o dono do e-mail' do
      expect { post '/api/v1/users', params:, as: :json }.to have_enqueued_mail(Identity::Mailer, :account_exists)
    end
  end

  context 'com cadastro simultaneo do mesmo e-mail' do
    it 'o segundo tambem responde 202 (o indice unico do banco barra a duplicata)' do
      allow_any_instance_of(User).to receive(:save!).and_raise(ActiveRecord::RecordNotUnique) # rubocop:disable RSpec/AnyInstance

      expect { post '/api/v1/users', params:, as: :json }.not_to change(User, :count)
      expect(response).to have_http_status(:accepted)
    end
  end

  context 'com dados invalidos' do
    before do
      create(:user, email: 'fulano@example.com')
      post '/api/v1/users', params: { user: { name: '', email: 'fulano@example.com', password: '123' } }, as: :json
    end

    it_behaves_like 'a problem response', :unprocessable_content

    it 'lista os erros por campo, sem dizer que o e-mail ja existe' do
      expect(json[:errors].keys).to contain_exactly(:name, :password)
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

      expect(response).to have_http_status(:accepted)
      expect(User.find_by(id: 999_999)).to be_nil
    end
  end
end
