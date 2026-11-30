# Device-facing OAuth endpoints. These speak the OAuth protocol to programs,
# not browsers, so they sit outside ApplicationController: no cookie
# authentication, no CSRF (clients authenticate per request, and API
# controllers have no forgery protection to skip), no browser guard, and
# errors render as OAuth JSON error responses.
class Oauth::BaseController < ActionController::API
  rate_limit to: 30, within: 1.minute, with: -> { render_rate_limit_exceeded }

  before_action :prevent_response_caching

  rescue_from Oauth::Error, with: :render_oauth_error

  private
    # The CLI is the built-in client and has no row, so @client stays nil for it.
    def require_recognized_client
      if params[:client_id] != Oauth::CLIENT_ID
        @client = Oauth::Client.find_by_client_id(params[:client_id])
        raise Oauth::Error.invalid_client if @client.nil?
      end
    end

    def prevent_response_caching
      response.headers["Cache-Control"] = "no-store"
    end

    def render_oauth_error(error)
      render json: error, status: error.http_status
    end

    def render_rate_limit_exceeded
      response.headers["Retry-After"] = "60"
      render json: Oauth::Error.slow_down("Too many requests"), status: :too_many_requests
    end
end
