# RFC 7591 Dynamic Client Registration, so an app such as an MCP connector can
# register itself before sending a user to the consent page. Anyone can
# register; what a client gets is decided by the user who approves it.
class Oauth::ClientsController < Oauth::BaseController
  rate_limit to: 60, within: 1.hour, name: "registrations", with: -> { render_rate_limit_exceeded }

  def create
    if Current.account.outside_apps_any?
      client = Oauth::Client.register(client_metadata)
      render json: client.registration_response, status: :created
    else
      raise Oauth::Error.invalid_client_metadata("This Writebook doesn't accept app registrations")
    end
  end

  private
    def client_metadata
      params.permit(:client_name, :token_endpoint_auth_method, redirect_uris: [], grant_types: [], response_types: [])
    end
end
