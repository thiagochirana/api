# frozen_string_literal: true

class UserPolicy < ApplicationPolicy
  def create? = true
  def show? = user.present? && record == user
end
