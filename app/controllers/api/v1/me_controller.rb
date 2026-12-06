# frozen_string_literal: true

module Api
  module V1
    class MeController < BaseController
      # GET /api/v1/me
      def show
        authorize Current.user, :show?
        render_resource Current.user, serializer: UserSerializer
      end
    end
  end
end
