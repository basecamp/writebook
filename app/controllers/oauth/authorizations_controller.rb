# RFC 6749 §4.1 authorization endpoint for registered clients, with PKCE S256
# required. A signed-in user sees which app is asking and for what, then
# approves (create) or denies (destroy), and is sent back to the app's
# redirect URI either way. Third-party apps are never approved without asking,
# and get read-only access unless the user picks more and the app asked for it.
class Oauth::AuthorizationsController < ApplicationController
  # The client is checked before sign-in, so a request naming an unknown client
  # or an unregistered redirect URI shows an error page and never redirects
  # anywhere. Read-only tokens are still refused first, as on every page.
  skip_before_action :require_authentication
  before_action :set_client, :require_authentication, :ensure_signed_in_with_a_session
  before_action :validate_authorization_request, except: :destroy

  helper_method :authorization_request_params

  def new
  end

  def create
    code = Oauth::AuthorizationCode.generate!(client: @client, user: Current.user,
      redirect_uri: @redirect_uri, code_challenge: params[:code_challenge], scope: granted_scope)

    redirect_to_client code: code.raw_code
  end

  def destroy
    redirect_to_client error: "access_denied"
  end

  private
    # With outside apps off, nothing is fetched or looked up at all.
    def set_client
      if Current.account.outside_apps_off?
        render :not_allowed, status: :forbidden
      else
        @client = Oauth::Client.resolve(params[:client_id])
        @redirect_uri = params[:redirect_uri]

        if !@client&.redirect_uri_registered?(@redirect_uri)
          render :invalid, status: :bad_request
        elsif !Current.account.allows_outside_app?(@client)
          render :not_allowed, status: :forbidden
        end
      end
    end

    def validate_authorization_request
      if params[:response_type] != "code"
        redirect_to_client error: "unsupported_response_type"
      elsif params[:code_challenge_method] != "S256" || !Oauth::Pkce.valid_challenge?(params[:code_challenge])
        redirect_to_client error: "invalid_request", error_description: "PKCE with code_challenge_method S256 is required"
      else
        @scope = Oauth::AuthorizationCode.normalize_scope(params[:scope])
      end
    rescue Oauth::Error => error
      redirect_to_client error: error.code
    end

    def granted_scope
      if @scope == Oauth::Scoped::FULL && params[:access] == Oauth::Scoped::FULL
        Oauth::Scoped::FULL
      else
        Oauth::Scoped::READ
      end
    end

    def authorization_request_params
      params.permit(:client_id, :redirect_uri, :response_type, :code_challenge, :code_challenge_method, :state)
        .to_h.merge(scope: @scope)
    end

    def redirect_to_client(response_params)
      uri = URI.parse(@redirect_uri)
      uri.query = [ uri.query, response_params.merge(state: state).compact.to_query ].compact_blank.join("&")

      redirect_to uri.to_s, allow_other_host: true
    end

    def state
      params[:state] if params[:state].is_a?(String)
    end
end
