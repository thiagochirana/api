# frozen_string_literal: true

# Tudo negado por padrao: cada policy libera explicitamente o que precisa.
class ApplicationPolicy
  attr_reader :user, :record

  def initialize(user, record)
    @user = user
    @record = record
  end

  def index? = false
  def show? = false
  def create? = false
  def new? = create?
  def update? = false
  def edit? = update?
  def destroy? = false

  class Scope
    def initialize(user, scope)
      @user = user
      @scope = scope
    end

    def resolve
      raise NoMethodError, "Defina #resolve em #{self.class}"
    end

    private

    attr_reader :user, :scope
  end
end
