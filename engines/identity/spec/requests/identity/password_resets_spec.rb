# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Password reset' do
  let(:user) { create(:user, password: 'senha-antiga-1') }

  describe 'POST /api/v1/password_reset' do
    it 'envia o e-mail de redefinicao' do
      expect { post '/api/v1/password_reset', params: { password_reset: { email: user.email.upcase } }, as: :json }
        .to have_enqueued_mail(Identity::Mailer, :password_reset)

      expect(response).to have_http_status(:accepted)
    end

    it 'responde igual para e-mail inexistente (nao revela quem tem conta)' do
      expect { post '/api/v1/password_reset', params: { password_reset: { email: 'ninguem@example.com' } }, as: :json }
        .not_to have_enqueued_mail(Identity::Mailer, :password_reset)

      expect(response).to have_http_status(:accepted)
    end
  end

  describe 'PATCH /api/v1/password_reset' do
    let(:token) { user.password_reset_token }

    def reset(token:, password: 'senha-nova-123')
      patch '/api/v1/password_reset', params: { password_reset: { token:, password: } }, as: :json
    end

    it 'troca a senha, encerra as sessoes e confirma o e-mail' do
      create(:identity_session, user:)

      reset(token:)

      expect(response).to have_http_status(:no_content)
      expect(user.reload.authenticate('senha-nova-123')).to be_truthy
      expect(user.sessions).to be_empty
      expect(user).to be_email_confirmed
    end

    it 'o token so vale uma vez' do
      reset(token:)
      reset(token:, password: 'outra-senha-123')

      expect(response).to have_http_status(:unprocessable_content)
    end

    context 'com token invalido' do
      before { reset(token: 'invalido') }

      it_behaves_like 'a problem response', :unprocessable_content

      it 'aponta o campo token' do
        expect(json[:errors][:token]).to contain_exactly(include(code: 'invalid'))
      end
    end

    context 'com token expirado' do
      before do
        token
        travel Identity.password_reset_ttl + 1.second
        reset(token:)
      end

      it_behaves_like 'a problem response', :unprocessable_content
    end

    context 'com senha vazia ou curta' do
      it 'nao troca a senha' do
        reset(token:, password: '')
        expect(json[:errors]).to have_key(:password)

        reset(token:, password: '123')
        expect(json[:errors]).to have_key(:password)
        expect(user.reload.authenticate('senha-antiga-1')).to be_truthy
      end
    end
  end
end
