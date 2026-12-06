# frozen_string_literal: true

module Identity
  class ApplicationRecord < ActiveRecord::Base
    self.abstract_class = true
  end
end
