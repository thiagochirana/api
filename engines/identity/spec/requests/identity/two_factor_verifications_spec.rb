# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'POST /api/v1/two_factor_verification' do
  let(:user) { create(:user) }
  let(:headers) { auth_headers(user) }

  def verify(**attributes)
    post '/api/v1/two_factor_verification', params: { two_factor_verification: attributes }, headers:, as: :json
  end

  context 'com 2FA ativo' do
    let!(:credential) { enable_two_factor(user) }

    it 'valida a sessao com o codigo do app' do
      verify(code: totp_code(user))

      expect(response).to have_http_status(:ok)
      expect(json[:data]).to include(current: true, two_factor_verified_at: be_present)
    end

    it 'libera as rotas que exigem 2FA so para esta sessao' do
      other_headers = auth_headers(user)
      verify(code: totp_code(user))

      delete '/api/v1/two_factor', headers: other_headers
      expect(response).to have_http_status(:forbidden)

      delete '/api/v1/two_factor', headers: headers
      expect(response).to have_http_status(:no_content)
    end

    it 'aceita um codigo de recuperacao, uma unica vez' do
      code = credential.enable!.first

      verify(recovery_code: code)
      expect(response).to have_http_status(:ok)

      verify(recovery_code: code)
      expect(response).to have_http_status(:unprocessable_content)
    end

    context 'com codigo invalido' do
      before { verify(code: 'abcdef') }

      it_behaves_like 'a problem response', :unprocessable_content

      it 'nao valida a sessao' do
        expect(user.sessions.sole).not_to be_two_factor_verified
      end
    end

    context 'sem codigo' do
      before { verify(code: '') }

      it_behaves_like 'a problem response', :unprocessable_content
    end
  end

  context 'sem 2FA ativo' do
    before { verify(code: '123456') }

    it_behaves_like 'a problem response', :conflict
  end

  it_behaves_like 'requires authentication' do
    before { verify(code: '123456') }
  end
end
