require "test_helper"

class Oauth::McpServerTest < ActiveSupport::TestCase
  test "MCP_SERVER_URL is put in canonical form" do
    {
      "HTTPS://MCP.Example.com:443/mcp/" => "https://mcp.example.com/mcp",
      "https://mcp.example.com/mcp" => "https://mcp.example.com/mcp",
      "http://localhost:8080/mcp/" => "http://localhost:8080/mcp",
      "https://mcp.example.com/" => "https://mcp.example.com"
    }.each do |configured, canonical|
      configure_mcp_server configured
      assert_equal canonical, Oauth::McpServer.url
    end
  end

  test "an MCP_SERVER_URL tokens can't be bound to is refused" do
    [ "mcp.example.com/mcp", "ftp://mcp.example.com/mcp", "https://mcp.example.com/mcp#x", "https://user@mcp.example.com/mcp", "https://exa mple.com" ].each do |configured|
      configure_mcp_server configured
      assert_raises(ArgumentError, configured) { Oauth::McpServer.url }
    end
  end

  test "a resource is compared with the canonical form" do
    configure_mcp_server "HTTPS://MCP.Example.com/mcp/"
    assert_equal "https://mcp.example.com/mcp", Oauth::McpServer.audience_for("https://mcp.example.com/mcp")
  end
end
