# frozen_string_literal: true

require 'rails_helper'

# Macro require_confirmed_email (Identity::Authentication), testado num
# controller descartavel montado so para este spec.
RSpec.describe 'require_confirmed_email' do
  let(:controller_class) do
    Class.new(Api::V1::BaseController) do
      require_confirmed_email

      def self.name = 'ConfirmedOnlyController'

      def show
        skip_authorization
        head :no_content
      end
    end
  end
  let(:user) { create(:user) }

  before do
    stub_const('ConfirmedOnlyController', controller_class)
    Rails.application.routes.disable_clear_and_finalize = true
    Rails.application.routes.draw { get '/confirmed_only' => 'confirmed_only#show' }
  end

  after { Rails.application.reload_routes! }

  it 'bloqueia quem nao confirmou o e-mail' do
    get '/confirmed_only', headers: auth_headers(user)

    expect(response).to have_http_status(:forbidden)
    expect(json[:code]).to eq('email_not_confirmed')
  end

  it 'libera quem confirmou' do
    user.confirm_email!
    get '/confirmed_only', headers: auth_headers(user)

    expect(response).to have_http_status(:no_content)
  end
end
