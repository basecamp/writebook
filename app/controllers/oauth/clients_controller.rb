# RFC 7591 Dynamic Client Registration, so an app such as an MCP connector can
# register itself before sending a user to the consent page. Anyone can
# register; what a client gets is decided by the user who approves it.
class Oauth::ClientsController < Oauth::BaseController
  # Hosted connectors register from a few shared addresses.
  rate_limit to: 10, within: 1.minute, name: "registrations", with: -> { render_rate_limit_exceeded }

  def create
    if Current.account.outside_apps_any?
      client = Oauth::Client.register(client_metadata)
      render json: client.registration_response, status: :created
    else
      raise Oauth::Error.invalid_client_metadata("This Writebook doesn't accept app registrations")
    end
  end

  private
    # The fields as sent, so Oauth::Client.register can refuse one of the wrong
    # type instead of strong parameters quietly dropping it.
    def client_metadata
      request.request_parameters.slice(*Oauth::Client::REGISTRATION_FIELDS).with_indifferent_access
    end
end
