class Oauth::TokensController < Oauth::BaseController
  before_action :require_recognized_client, :require_allowed_client, unless: :token_exchange?
  before_action :require_mcp_server, if: :token_exchange?

  rate_limit to: 600, within: 1.minute, by: -> { Oauth::MCP_SERVER_CLIENT_ID }, name: "mcp_server",
    if: :mcp_server_authenticated?, with: -> { render_rate_limit_exceeded }

  def create
    case params[:grant_type]
    when "authorization_code"
      redeem_authorization_code
    when Oauth::DEVICE_CODE_GRANT_TYPE
      redeem_device_code
    when "refresh_token"
      rotate_refresh_token
    when Oauth::TOKEN_EXCHANGE_GRANT_TYPE
      exchange_token
    else
      raise Oauth::Error.unsupported_grant_type
    end
  end

  private
    def token_exchange?
      params[:grant_type] == Oauth::TOKEN_EXCHANGE_GRANT_TYPE
    end

    def require_mcp_server
      if request.query_parameters.key?("client_secret")
        raise Oauth::Error.invalid_request("Send client_secret in the request body, not the URL")
      elsif !mcp_server_authenticated?
        raise Oauth::Error.invalid_client
      end
    end

    # An app the account no longer allows can't finish connecting or renew
    # its tokens. The CLI is always allowed.
    def require_allowed_client
      if @client && !Current.account.allows_outside_app?(@client)
        raise Oauth::Error.unauthorized_client("This Writebook doesn't allow this app")
      end
    end

    def redeem_authorization_code
      code = Oauth::AuthorizationCode.find_by_raw_code(params[:code])

      if code.nil?
        raise Oauth::Error.invalid_grant("Invalid authorization code")
      end

      access_token, refresh_token = code.redeem!(client: @client,
        redirect_uri: params[:redirect_uri], code_verifier: params[:code_verifier], audience: requested_audience)

      render json: token_response(access_token, refresh_token)
    end

    def redeem_device_code
      if @client
        raise Oauth::Error.unauthorized_client
      end

      grant = Oauth::DeviceGrant.find_by_raw_device_code(params[:device_code])

      if grant.nil?
        raise Oauth::Error.invalid_grant("Invalid device code")
      end

      grant.judge_poll! approval_code: params[:approval_code].presence
      access_token, refresh_token = grant.redeem!

      render json: token_response(access_token, refresh_token)
    end

    def rotate_refresh_token
      refresh_token = Oauth::RefreshToken.find_presented!(params[:refresh_token], client: @client, audience: requested_audience)
      successor = refresh_token.rotate!

      render json: token_response(successor.issue_access_token!, successor)
    end

    def exchange_token
      if params[:subject_token_type] != Oauth::ACCESS_TOKEN_TYPE
        raise Oauth::Error.invalid_request("subject_token_type must be #{Oauth::ACCESS_TOKEN_TYPE}")
      end

      access_token = Oauth::AccessToken.exchange_for_mcp_server!(params[:subject_token])

      render json: {
        access_token: access_token.raw_token,
        issued_token_type: Oauth::ACCESS_TOKEN_TYPE,
        token_type: "Bearer",
        expires_in: access_token.expires_in,
        scope: access_token.scope
      }
    end

    # RFC 8707: a token request may name the resource again, and it must be
    # the one the grant is bound to.
    def requested_audience
      Oauth::McpServer.audience_for(params[:resource])
    end

    def token_response(access_token, refresh_token)
      {
        access_token: access_token.raw_token,
        token_type: "Bearer",
        expires_in: Oauth::AccessToken::EXPIRES_IN.to_i,
        refresh_token: refresh_token.raw_token,
        scope: access_token.scope
      }
    end
end
