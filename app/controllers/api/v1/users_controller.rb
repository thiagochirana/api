# frozen_string_literal: true

module Api
  module V1
    class UsersController < BaseController
      allow_unauthenticated_access only: :create
      rate_limit to: 10, within: 10.minutes, only: :create, name: 'signup',
                 with: -> { render_problem(:too_many_requests) }

      # POST /api/v1/users
      def create
        user = User.new(user_params)
        authorize user

        user.save!
        render_resource user, serializer: UserSerializer, status: :created
      end

      private

      def user_params
        params.expect(user: %i[name email password])
      end
    end
  end
end
