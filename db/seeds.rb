# Outside apps that are verified on a new Writebook. Administrators can stop
# trusting them on the Outside apps page. Their metadata documents are fetched
# again the first time someone connects them.
Oauth::Client.insert_all [
  { uid: "https://claude.ai/oauth/mcp-oauth-client-metadata", name: "Claude",
    redirect_uris: %w[ https://claude.ai/api/mcp/auth_callback ] },
  { uid: "https://claude.ai/oauth/claude-code-client-metadata", name: "Claude Code",
    redirect_uris: %w[ http://localhost/callback http://127.0.0.1/callback ] },
  { uid: "https://chatgpt.com/oauth/client.json", name: "ChatGPT",
    redirect_uris: %w[ https://chatgpt.com/connector_platform_oauth_redirect ] },
  { uid: "https://grok.com/oauth/mcp-client.json", name: "Grok",
    redirect_uris: %w[ https://grok.com/connectors-oauth-exchange-code/ https://console.x.ai/connectors-oauth-exchange-code/
                       http://localhost:8787/callback http://127.0.0.1:8787/callback ] }
].map { it.merge(trusted_at: Time.current, metadata_expires_at: Time.current) }, unique_by: :uid
