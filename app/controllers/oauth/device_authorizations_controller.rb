# RFC 8628 §3.1-3.2: a CLI requests a device code and user code pair here,
# displays the user code, and polls the token endpoint while the user
# approves at the verification URL. Asking for scope "read" gets a read-only
# token; asking for nothing gets full access. Only the CLI uses the device
# flow; registered clients use authorization codes.
class Oauth::DeviceAuthorizationsController < Oauth::BaseController
  before_action :require_recognized_client, :require_cli

  def create
    grant = Oauth::DeviceGrant.generate!(scope: Oauth::DeviceGrant.normalize_scope(params[:scope]))

    render json: {
      device_code: grant.raw_device_code,
      user_code: grant.formatted_user_code,
      verification_uri: oauth_device_verification_url,
      verification_uri_complete: oauth_device_verification_url(user_code: grant.formatted_user_code),
      expires_in: Oauth::DeviceGrant::EXPIRES_IN.to_i,
      interval: Oauth::DeviceGrant::POLLING_INTERVAL.to_i
    }
  end

  private
    def require_cli
      raise Oauth::Error.unauthorized_client if @client
    end
end
