# Fail at boot, not at the first sign-in, when MCP_SERVER_URL isn't a URL
# tokens can be bound to.
Rails.application.config.after_initialize { Oauth::McpServer.url }
