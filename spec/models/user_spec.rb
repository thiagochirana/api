# frozen_string_literal: true

require 'rails_helper'

RSpec.describe User do
  subject(:user) { build(:user) }

  # E-mail, senha e sessoes: engines/identity/spec/models/identity/authenticatable_spec.rb
  describe 'validacoes' do
    it { is_expected.to validate_presence_of(:name) }
    it { is_expected.to validate_length_of(:name).is_at_most(120) }
  end

  describe 'normalizacao' do
    it 'remove espacos extras do nome' do
      expect(described_class.new(name: '  Fulano   de  Tal ').name).to eq('Fulano de Tal')
    end
  end
end
