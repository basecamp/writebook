# The self-hosted MCP server (writebook mcp serve), set up with MCP_SERVER_URL
# and MCP_SERVER_SECRET. An app asks for a token bound to the server's URL
# (RFC 8707). Writebook's API refuses that token, and the server exchanges it
# for a short-lived one it can use (RFC 8693), signing in as
# Oauth::MCP_SERVER_CLIENT_ID with the secret.
module Oauth::McpServer
  extend self

  SECRET_MINIMUM_LENGTH = 32

  def url
    Rails.configuration.x.mcp_server.url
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

  # A resource parameter names the MCP server exactly, or it's refused. Not
  # sending one asks for an unbound token.
  def audience_for(resource)
    if resource.nil?
      nil
    elsif url.present? && resource.is_a?(String) && resource == url
      resource
    else
      raise Oauth::Error.invalid_target
    end
  end
end
