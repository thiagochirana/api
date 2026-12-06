# frozen_string_literal: true

require 'rails_helper'

RSpec.describe ApplicationPolicy do
  subject(:policy) { described_class.new(build(:user), Object.new) }

  it 'nega tudo por padrao' do
    %i[index? show? create? new? update? edit? destroy?].each do |action|
      expect(policy.public_send(action)).to be(false), "esperava #{action} = false"
    end
  end

  it 'exige que o Scope defina #resolve' do
    expect { described_class::Scope.new(nil, User).resolve }.to raise_error(NoMethodError)
  end
end
