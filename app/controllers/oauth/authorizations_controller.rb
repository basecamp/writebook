# RFC 6749 §4.1 authorization endpoint for registered clients, with PKCE S256
# required. A signed-in user sees which app is asking and for what, then
# approves (create) or denies (destroy), and is sent back to the app's
# redirect URI either way. Third-party apps are never approved without asking,
# and get read-only access unless the user picks more and the app asked for it.
# Managing people and settings also needs the user to tick it, and to be an
# administrator.
class Oauth::AuthorizationsController < ApplicationController
  # A person reading consent pages doesn't open more than a few a minute.
  rate_limit to: 10, within: 1.minute, with: -> { render_rate_limited }

  # The client is checked before sign-in, so a request naming an unknown client
  # or an unregistered redirect URI shows an error page and never redirects
  # anywhere. Before sign-in only clients Writebook already knows are looked
  # at: a metadata document is fetched only for a signed-in user. Read-only
  # tokens are still refused first, as on every page.
  skip_before_action :require_authentication
  before_action :require_allowed_client_id, :check_known_client
  before_action :require_authentication, :ensure_signed_in_with_a_session
  rate_limit to: 2, within: 1.minute, by: -> { Current.user.id }, name: "metadata_documents",
    if: :fetches_metadata_document?, with: -> { render_rate_limited }
  before_action :set_client
  before_action :validate_authorization_request, except: :destroy

  helper_method :authorization_request_params

  def new
  end

  def create
    code = Oauth::AuthorizationCode.generate!(client: @client, user: Current.user,
      redirect_uri: @redirect_uri, code_challenge: params[:code_challenge], scope: granted_scope, audience: @audience)

    redirect_to_client code: code.raw_code
  end

  def destroy
    redirect_to_client error: "access_denied"
  end

  private
    # With outside apps off nothing is looked up at all, and with verified
    # apps only, nothing is fetched from a host that isn't recognized.
    def require_allowed_client_id
      unless Current.account.allows_outside_app_client_id?(params[:client_id])
        render :not_allowed, status: :forbidden
      end
    end

    # A document client whose cached copy is stale is left to set_client,
    # which fetches it again, so an app that changed its redirect URIs isn't
    # checked against the old ones.
    def check_known_client
      if client = Oauth::Client.find_by_client_id(params[:client_id])
        refuse_unusable_client(client) unless client.metadata_document? && !client.metadata_fresh?
      elsif !Oauth::ClientMetadataDocument.url?(params[:client_id])
        render :invalid, status: :bad_request
      end
    end

    def fetches_metadata_document?
      Oauth::ClientMetadataDocument.url?(params[:client_id]) && !Oauth::Client.find_by_client_id(params[:client_id])&.metadata_fresh?
    end

    def set_client
      @client = Oauth::Client.resolve(params[:client_id])
      @redirect_uri = params[:redirect_uri]
      refuse_unusable_client(@client)
    end

    def refuse_unusable_client(client)
      if !client&.redirect_uri_registered?(params[:redirect_uri])
        render :invalid, status: :bad_request
      elsif !Current.account.allows_outside_app?(client)
        render :not_allowed, status: :forbidden
      end
    end

    def validate_authorization_request
      if params[:response_type] != "code"
        refuse_authorization_request error: "unsupported_response_type"
      elsif params[:code_challenge_method] != "S256" || !Oauth::Pkce.valid_challenge?(params[:code_challenge])
        refuse_authorization_request error: "invalid_request", error_description: "PKCE with code_challenge_method S256 is required"
      else
        @scope = Oauth::AuthorizationCode.normalize_scope(params[:scope])
        # Outside apps connect through the MCP server when there is one, so
        # their grants are bound to it whether or not they name it.
        @audience = Oauth::McpServer.audience_for(params[:resource]) || Oauth::McpServer.url

        # A token bound to the MCP server can never use admin: exchanging it
        # drops admin.
        @scope = Oauth::AuthorizationCode.without_admin(@scope) if @audience
      end
    rescue Oauth::Error => error
      refuse_authorization_request error: error.code
    end

    # Anyone can register a client with any https redirect URI, so a malformed
    # request from an unverified app shows an error page instead of sending
    # the user to that URI without a click.
    def refuse_authorization_request(response_params)
      if @client.verified?
        redirect_to_client response_params
      else
        render :invalid, status: :bad_request
      end
    end

    def granted_scope
      if @scope != Oauth::Scoped::READ && params[:access] == Oauth::Scoped::FULL
        Oauth::AuthorizationCode.grantable_scope(@scope, user: Current.user, admin_confirmed: params[:admin] == "1")
      else
        Oauth::Scoped::READ
      end
    end

    def authorization_request_params
      params.permit(:client_id, :redirect_uri, :response_type, :code_challenge, :code_challenge_method, :state, :resource)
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

    def render_rate_limited
      render :rate_limited, status: :too_many_requests
    end
end
