# frozen_string_literal: true

class UserSerializer
  include Alba::Resource

  attributes :id, :name, :email, :email_confirmed_at, :created_at, :updated_at

  attribute :two_factor_enabled, &:two_factor_enabled?
end
