# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Identity::Mailer do
  let(:user) { create(:user) }

  describe '#email_confirmation' do
    subject(:mail) { described_class.with(user:, locale: 'pt-BR').email_confirmation }

    it 'envia o link com um token de confirmacao valido' do
      token = Rack::Utils.parse_query(URI(mail.text_part.body.to_s[%r{https?://\S+}]).query)['token']

      expect(mail.to).to eq([user.email])
      expect(mail.subject).to eq('Confirme seu e-mail')
      expect(User.find_by_token_for(:email_confirmation, token)).to eq(user)
    end
  end

  describe '#account_exists' do
    subject(:mail) { described_class.with(user:, locale: 'pt-BR').account_exists }

    it 'avisa o dono do e-mail e manda o link de redefinir a senha' do
      token = Rack::Utils.parse_query(URI(mail.text_part.body.to_s[%r{https?://\S+}]).query)['token']

      expect(mail.to).to eq([user.email])
      expect(mail.subject).to eq('Você já tem uma conta')
      expect(User.find_by_password_reset_token(token)).to eq(user)
    end
  end

  describe '#password_reset' do
    subject(:mail) { described_class.with(user:, locale: 'en').password_reset }

    it 'envia o link com um token de redefinicao valido, no idioma pedido' do
      token = Rack::Utils.parse_query(URI(mail.html_part.body.to_s[/href="([^"]+)"/, 1]).query)['token']

      expect(mail.subject).to eq('Password reset')
      expect(User.find_by_password_reset_token(token)).to eq(user)
    end
  end
end
