# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Two factor' do
  let(:user) { create(:user) }
  let(:headers) { auth_headers(user) }

  describe 'POST /api/v1/two_factor' do
    it 'gera o segredo para o app autenticador, ainda sem ativar' do
      post '/api/v1/two_factor', headers: headers

      expect(response).to have_http_status(:created)
      expect(json[:data]).to include(secret: be_present, provisioning_uri: start_with('otpauth://totp/'))
      expect(user.reload.two_factor_enabled?).to be(false)
    end

    it 'gera um segredo novo a cada chamada enquanto nao ativar' do
      post '/api/v1/two_factor', headers: headers
      first = json[:data][:secret]
      post '/api/v1/two_factor', headers: headers

      expect(json[:data][:secret]).not_to eq(first)
      expect(Identity::OtpCredential.where(user:).count).to eq(1)
    end

    context 'com 2FA ja ativo' do
      before do
        enable_two_factor(user)
        post '/api/v1/two_factor', headers: auth_headers(user, two_factor_verified: true)
      end

      it_behaves_like 'a problem response', :conflict
    end

    it_behaves_like 'requires authentication' do
      before { post '/api/v1/two_factor', headers: }
    end
  end

  describe 'PATCH /api/v1/two_factor' do
    before { post '/api/v1/two_factor', headers: }

    it 'ativa com um codigo valido e devolve os codigos de recuperacao' do
      patch '/api/v1/two_factor', params: { two_factor: { code: totp_code(user) } }, headers:, as: :json

      expect(response).to have_http_status(:ok)
      expect(json[:data][:recovery_codes].size).to eq(Identity::OtpCredential::RECOVERY_CODES)
      expect(user.reload.two_factor_enabled?).to be(true)
    end

    it 'deixa a sessao atual validada (nao pede o codigo de novo em seguida)' do
      patch '/api/v1/two_factor', params: { two_factor: { code: totp_code(user) } }, headers:, as: :json

      expect(user.sessions.sole).to be_two_factor_verified
    end

    context 'com codigo invalido' do
      before do
        patch '/api/v1/two_factor', params: { two_factor: { code: '00000x' } }, headers:, as: :json
      end

      it_behaves_like 'a problem response', :unprocessable_content

      it 'nao ativa' do
        expect(user.reload.two_factor_enabled?).to be(false)
      end
    end

    context 'com 2FA ja ativo' do
      before do
        patch '/api/v1/two_factor', params: { two_factor: { code: totp_code(user) } }, headers:, as: :json
        patch '/api/v1/two_factor', params: { two_factor: { code: totp_code(user) } }, headers:, as: :json
      end

      it_behaves_like 'a problem response', :conflict
    end
  end

  describe 'PATCH /api/v1/two_factor sem configurar antes' do
    before { patch '/api/v1/two_factor', params: { two_factor: { code: '123456' } }, headers:, as: :json }

    it_behaves_like 'a problem response', :not_found
  end

  describe 'DELETE /api/v1/two_factor' do
    before { enable_two_factor(user) }

    context 'com 2FA validado ha pouco' do
      let(:headers) { auth_headers(user, two_factor_verified: true) }

      it 'desativa' do
        delete '/api/v1/two_factor', headers: headers

        expect(response).to have_http_status(:no_content)
        expect(user.reload.two_factor_enabled?).to be(false)
      end
    end

    context 'sem validar o 2FA' do
      before { delete '/api/v1/two_factor', headers: }

      it_behaves_like 'a problem response', :forbidden

      it 'mantem o 2FA ativo' do
        expect(user.reload.two_factor_enabled?).to be(true)
      end
    end
  end
end
