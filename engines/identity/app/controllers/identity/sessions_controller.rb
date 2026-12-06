# frozen_string_literal: true

module Identity
  class SessionsController < ApplicationController
    allow_unauthenticated_access only: :create
    rate_limit to: 10, within: 3.minutes, only: :create, name: 'login', with: :too_many_requests

    # GET /sessions
    # Sessoes ativas do usuario logado (dispositivos conectados).
    def index
      sessions = Current.user.sessions.active.order(created_at: :desc)

      render_collection sessions, serializer: SessionSerializer, params: { current_session: Current.session }
    end

    # POST /sessions  (login)
    def create
      # authenticate_by tem tempo constante (nao revela se o e-mail existe).
      user = Identity.user_model.authenticate_by(email: session_params[:email].to_s,
                                                 password: session_params[:password].to_s)
      return render_problem(:unauthorized, detail: I18n.t('identity.errors.invalid_credentials')) unless user

      render_resource start_new_session_for(user), serializer: SessionTokenSerializer, status: :created
    end

    # DELETE /sessions/:id      revoga outra sessao do usuario
    # DELETE /sessions/current  logout
    def destroy
      session = params[:id] == 'current' ? Current.session : Current.user.sessions.find(params.expect(:id))

      session.destroy!
      head :no_content
    end

    private

    def session_params
      params.expect(session: %i[email password])
    end
  end
end
