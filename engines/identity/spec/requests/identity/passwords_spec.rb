# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'PATCH /api/v1/password' do
  let(:user) { create(:user, password: 'senha-antiga-1') }
  let(:headers) { auth_headers(user) }
  let(:params) { { password: { password_challenge: 'senha-antiga-1', password: 'senha-nova-123' } } }

  def change_password(params)
    patch '/api/v1/password', params:, headers:, as: :json
  end

  it 'troca a senha e encerra as outras sessoes, mantendo a atual' do
    other = create(:identity_session, user:)

    change_password(params)

    expect(response).to have_http_status(:no_content)
    expect(user.reload.authenticate('senha-nova-123')).to be_truthy
    expect(Identity::Session.exists?(other.id)).to be(false)

    get '/api/v1/me', headers: headers
    expect(response).to have_http_status(:ok)
  end

  context 'com a senha atual errada' do
    before { change_password(password: params[:password].merge(password_challenge: 'errada')) }

    it_behaves_like 'a problem response', :unprocessable_content

    it 'aponta a senha atual' do
      expect(json[:errors]).to have_key(:password_challenge)
    end
  end

  context 'sem a senha atual' do
    before { change_password(password: { password: 'senha-nova-123' }) }

    it_behaves_like 'a problem response', :unprocessable_content
  end

  context 'com senha nova vazia' do
    before { change_password(password: params[:password].merge(password: '')) }

    it_behaves_like 'a problem response', :unprocessable_content
  end

  context 'com 2FA ativo' do
    before { enable_two_factor(user) }

    context 'sem validar o 2FA nesta sessao' do
      before { change_password(params) }

      it_behaves_like 'a problem response', :forbidden

      it 'informa que falta o 2FA' do
        expect(json[:code]).to eq('two_factor_required')
      end
    end

    context 'com 2FA validado ha pouco' do
      let(:headers) { auth_headers(user, two_factor_verified: true) }

      it 'troca a senha' do
        change_password(params)
        expect(response).to have_http_status(:no_content)
      end
    end

    context 'com a validacao do 2FA expirada' do
      let(:headers) { auth_headers(user, two_factor_verified: true) }

      before do
        headers
        travel Identity.two_factor_verification_ttl + 1.second
        change_password(params)
      end

      it_behaves_like 'a problem response', :forbidden
    end
  end

  it_behaves_like 'requires authentication' do
    before { change_password(params) }
  end
end
