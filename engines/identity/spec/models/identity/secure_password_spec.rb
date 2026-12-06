# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Identity::SecurePassword do
  let(:user) { create(:user, password: 'senha-forte-123') }

  def stored_value(column, table: 'users', id: user.id)
    ActiveRecord::Base.connection.select_value("SELECT #{column} FROM #{table} WHERE id = #{id}")
  end

  describe 'hash da senha' do
    it 'usa Argon2id' do
      expect(user.password_digest).to start_with('$argon2id$')
    end

    it 'gera um salt novo a cada hash' do
      other = create(:user, password: 'senha-forte-123')
      expect(other.password_digest).not_to eq(user.password_digest)
    end

    it 'autentica so a senha certa' do
      expect(user.authenticate('senha-forte-123')).to eq(user)
      expect(user.authenticate('errada')).to be(false)
    end

    it 'funciona com authenticate_by' do
      expect(User.authenticate_by(email: user.email, password: 'senha-forte-123')).to eq(user)
      expect(User.authenticate_by(email: user.email, password: 'errada')).to be_nil
    end

    it 'recusa hash em formato desconhecido (ex.: BCrypt legado) sem levantar erro' do
      user.update_column(:password_digest, '$2a$12$abcdefghijklmnopqrstuuabcdefghijklmnopqrstuvwxyz012') # rubocop:disable Rails/SkipsModelValidations
      expect(user.reload.authenticate('senha-forte-123')).to be(false)
    end

    it 'rejeita senha acima do limite' do
      user.password = 'a' * (described_class::MAX_LENGTH + 1)
      expect(user).not_to be_valid
    end

    it 'refaz o hash no login quando os custos mudam, sem derrubar sessoes' do
      other_session = user.sessions.create!
      original = Identity.argon2_options
      Identity.argon2_options = original.merge(t_cost: original[:t_cost] + 1)

      expect { user.reload.authenticate('senha-forte-123') }.to(change { user.reload.password_digest })
      expect(user.password_digest).to start_with(Identity::PasswordHasher.current_prefix)
      expect(Identity::Session.exists?(other_session.id)).to be(true)
    ensure
      Identity.argon2_options = original
    end
  end

  describe 'dados pessoais cifrados em repouso' do
    it 'nao guarda e-mail nem nome em claro' do
      expect(stored_value(:email)).not_to include(user.email)
      expect(stored_value(:name)).not_to include(user.name)
    end

    it 'continua buscando por e-mail (cifra deterministica)' do
      expect(User.find_by(email: user.email.upcase)).to eq(user)
    end

    it 'nao guarda IP nem user agent da sessao em claro' do
      session = user.sessions.create!(ip_address: '200.1.2.3', user_agent: 'iPhone')
      stored = stored_value('ip_address || user_agent', table: 'identity_sessions', id: session.id)

      expect(stored).not_to include('200.1.2.3')
      expect(stored).not_to include('iPhone')
    end
  end
end
