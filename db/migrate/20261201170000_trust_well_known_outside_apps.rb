class TrustWellKnownOutsideApps < ActiveRecord::Migration[8.0]
  APPS = [
    { uid: "https://claude.ai/oauth/mcp-oauth-client-metadata", name: "Claude",
      redirect_uris: %w[ https://claude.ai/api/mcp/auth_callback ] },
    { uid: "https://claude.ai/oauth/claude-code-client-metadata", name: "Claude Code",
      redirect_uris: %w[ http://localhost/callback http://127.0.0.1/callback ] },
    { uid: "https://chatgpt.com/oauth/client.json", name: "ChatGPT",
      redirect_uris: %w[ https://chatgpt.com/connector_platform_oauth_redirect ] },
    { uid: "https://grok.com/oauth/mcp-client.json", name: "Grok",
      redirect_uris: %w[ https://grok.com/connectors-oauth-exchange-code/ https://console.x.ai/connectors-oauth-exchange-code/
                         http://localhost:8787/callback http://127.0.0.1:8787/callback ] }
  ]

  class Client < ActiveRecord::Base
    self.table_name = "oauth_clients"
  end

  def up
    Client.insert_all APPS.map { it.merge(metadata_expires_at: Time.current) }, unique_by: :uid
    Client.where(uid: APPS.pluck(:uid)).update_all trusted_at: Time.current
  end

  def down
  end
end
