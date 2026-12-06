# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Email confirmation' do
  let(:user) { create(:user) }

  describe 'PATCH /api/v1/email_confirmation' do
    def confirm(token)
      patch '/api/v1/email_confirmation', params: { email_confirmation: { token: } }, as: :json
    end

    it 'confirma o e-mail sem precisar estar logado' do
      confirm(user.generate_token_for(:email_confirmation))

      expect(response).to have_http_status(:no_content)
      expect(user.reload).to be_email_confirmed
    end

    it 'e idempotente' do
      token = user.generate_token_for(:email_confirmation)
      confirm(token)

      expect { confirm(token) }.not_to(change { user.reload.email_confirmed_at })
      expect(response).to have_http_status(:no_content)
    end

    context 'com token invalido' do
      before { confirm('invalido') }

      it_behaves_like 'a problem response', :unprocessable_content
    end
  end

  describe 'POST /api/v1/email_confirmation' do
    let!(:headers) { auth_headers(user) }

    it 'reenvia o e-mail' do
      expect { post '/api/v1/email_confirmation', headers: }
        .to have_enqueued_mail(Identity::Mailer, :email_confirmation)

      expect(response).to have_http_status(:accepted)
    end

    context 'com e-mail ja confirmado' do
      before do
        user.confirm_email!
        post '/api/v1/email_confirmation', headers:
      end

      it_behaves_like 'a problem response', :conflict
    end

    it_behaves_like 'requires authentication' do
      before { post '/api/v1/email_confirmation', headers: }
    end
  end
end
