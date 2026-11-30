module OauthTestHelper
  DAVIDS_ACCESS_TOKEN = "wb_at_#{"d" * 64}"
  DAVIDS_ADMIN_ACCESS_TOKEN = "wb_at_#{"a" * 64}"
  DAVIDS_CLAUDE_ACCESS_TOKEN = "wb_at_#{"c" * 64}"
  DAVIDS_CLAUDE_REFRESH_TOKEN = "wb_rt_#{"c" * 64}"
  DAVIDS_EXPIRED_ACCESS_TOKEN = "wb_at_#{"e" * 64}"
  DAVIDS_REFRESH_TOKEN = "wb_rt_#{"d" * 64}"
  JASONS_ACCESS_TOKEN = "wb_at_#{"j" * 64}"
  JASONS_REFRESH_TOKEN = "wb_rt_#{"j" * 64}"
  JZS_ACCESS_TOKEN = "wb_at_#{"z" * 64}"
  KEVINS_API_TOKEN = "wb_api_#{"k" * 64}"
  KEVINS_READ_ONLY_ACCESS_TOKEN = "wb_at_#{"r" * 64}"
  KEVINS_READ_ONLY_REFRESH_TOKEN = "wb_rt_#{"r" * 64}"

  MCP_SERVER_URL = "https://mcp.example.com/mcp"
  MCP_SERVER_SECRET = "mcp-server-secret-#{"s" * 32}"

  def self.included(base)
    base.setup { @mcp_server_config_before = Rails.configuration.x.mcp_server.values_at(:url, :secret) }
    base.teardown { configure_mcp_server(*@mcp_server_config_before) }
  end

  def configure_mcp_server(url = MCP_SERVER_URL, secret = MCP_SERVER_SECRET)
    Rails.configuration.x.mcp_server.url = url
    Rails.configuration.x.mcp_server.secret = secret
  end

  def bearer_headers(token = DAVIDS_ACCESS_TOKEN)
    { "Authorization" => "Bearer #{token}" }
  end
end
