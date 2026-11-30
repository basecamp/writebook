# The self-hosted MCP server (writebook mcp serve), set up with MCP_SERVER_URL
# and MCP_SERVER_SECRET. An app asks for a token bound to the server's URL
# (RFC 8707). Writebook's API refuses that token, and the server exchanges it
# for a short-lived one it can use (RFC 8693), signing in as
# Oauth::MCP_SERVER_CLIENT_ID with the secret.
module Oauth::McpServer
  extend self

  SECRET_MINIMUM_LENGTH = 32

  # MCP_SERVER_URL in canonical form: lowercase scheme and host, no default
  # port, no trailing slash. Tokens are bound to, and resources compared with,
  # this form.
  def url
    if url = Rails.configuration.x.mcp_server.url
      canonical(url)
    end
  end

  # A secret too short to resist guessing isn't used at all.
  def secret
    secret = Rails.configuration.x.mcp_server.secret
    secret if secret.to_s.length >= SECRET_MINIMUM_LENGTH
  end

  def authenticates?(client_secret)
    url.present? && secret.present? && client_secret.is_a?(String) &&
      ActiveSupport::SecurityUtils.secure_compare(client_secret, secret)
  end

  # A resource parameter names the MCP server exactly, in canonical form, or
  # it's refused. Not sending one names nothing.
  def audience_for(resource)
    if resource.nil?
      nil
    elsif url.present? && resource.is_a?(String) && resource == url
      resource
    else
      raise Oauth::Error.invalid_target
    end
  end

  private
    def canonical(url)
      uri = URI.parse(url)

      if uri.is_a?(URI::HTTP) && uri.host.present? && uri.userinfo.nil? && uri.fragment.nil?
        uri.scheme = uri.scheme.downcase
        uri.host = uri.host.downcase
        uri.path = uri.path.chomp("/")
        uri.to_s
      else
        raise ArgumentError, "MCP_SERVER_URL must be an http or https URL with a host and no fragment, like https://mcp.example.com/mcp"
      end
    rescue URI::InvalidURIError
      raise ArgumentError, "MCP_SERVER_URL isn't a valid URL"
    end
end
