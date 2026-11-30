require "test_helper"

class Oauth::ResourceIndicatorsTest < ActionDispatch::IntegrationTest
  CODE_VERIFIER = "v" * 43

  setup do
    configure_mcp_server
    @client = oauth_clients(:claude)
    sign_in :david
  end

  test "a token bound to the MCP server stays bound through refreshes and is refused by Writebook" do
    get new_oauth_authorization_url(authorization_params)
    assert_select "input[type=hidden][name=resource][value='#{MCP_SERVER_URL}']"

    code = approved_code
    assert_equal MCP_SERVER_URL, Oauth::AuthorizationCode.find_by_raw_code(code).audience

    exchange code, resource: MCP_SERVER_URL
    assert_response :success
    tokens = response.parsed_body
    assert_equal MCP_SERVER_URL, Oauth::AccessToken.find_by_raw_token(tokens["access_token"]).audience
    assert_equal MCP_SERVER_URL, Oauth::RefreshToken.find_by_raw_token(tokens["refresh_token"]).audience

    get books_url(format: :json), headers: bearer_headers(tokens["access_token"])
    assert_response :unauthorized
    assert_equal 'Bearer error="invalid_token"', response.headers["WWW-Authenticate"]

    get root_url, headers: bearer_headers(tokens["access_token"])
    assert_response :unauthorized

    refresh tokens["refresh_token"]
    assert_response :success
    rotated = response.parsed_body
    assert_equal MCP_SERVER_URL, Oauth::AccessToken.find_by_raw_token(rotated["access_token"]).audience
    assert_equal MCP_SERVER_URL, Oauth::RefreshToken.find_by_raw_token(rotated["refresh_token"]).audience

    refresh tokens["refresh_token"]
    assert_response :success
    assert_equal rotated["refresh_token"], response.parsed_body["refresh_token"]
    assert_equal MCP_SERVER_URL, Oauth::AccessToken.find_by_raw_token(response.parsed_body["access_token"]).audience

    refresh rotated["refresh_token"], resource: MCP_SERVER_URL
    assert_response :success
  end

  test "a code bound to the MCP server can be exchanged without naming the resource again" do
    exchange approved_code
    assert_response :success
    assert_equal MCP_SERVER_URL, Oauth::AccessToken.find_by_raw_token(response.parsed_body["access_token"]).audience
  end

  test "a refresh can't add, change or drop the audience" do
    refresh DAVIDS_CLAUDE_REFRESH_TOKEN, resource: MCP_SERVER_URL
    assert_oauth_error :invalid_target

    refresh DAVIDS_CLAUDE_REFRESH_TOKEN, resource: "https://other.example.com/mcp"
    assert_oauth_error :invalid_target

    refresh DAVIDS_CLAUDE_REFRESH_TOKEN
    assert_response :success
    assert_nil Oauth::AccessToken.find_by_raw_token(response.parsed_body["access_token"]).audience
  end

  test "with an MCP server set up, an app's grant is bound to it even when it doesn't name it" do
    exchange approved_code(resource: nil)
    assert_response :success
    assert_equal MCP_SERVER_URL, Oauth::AccessToken.find_by_raw_token(response.parsed_body["access_token"]).audience

    configure_mcp_server nil, nil
    exchange approved_code(resource: nil)
    assert_response :success
    assert_nil Oauth::AccessToken.find_by_raw_token(response.parsed_body["access_token"]).audience
  end

  test "a bound grant offers no admin and never gets it" do
    get new_oauth_authorization_url(authorization_params(scope: "read write admin"))
    assert_response :success
    assert_select "input[name=admin]", count: 0
    assert_select "input[name=access][value='read write']"

    exchange approved_code(scope: "read write admin", access: "read write", admin: "1")
    assert_equal "read write", response.parsed_body["scope"]
  end

  test "the CLI's device flow is never bound" do
    post oauth_device_authorizations_url, params: { client_id: Oauth::CLIENT_ID }
    device_code = response.parsed_body["device_code"]
    grant = Oauth::DeviceGrant.find_by_raw_device_code(device_code)
    patch oauth_device_verification_url, params: { user_code: grant.user_code, initiation_confirmed: "1" }

    post oauth_tokens_url, params: { client_id: Oauth::CLIENT_ID, grant_type: Oauth::DEVICE_CODE_GRANT_TYPE, device_code: device_code }
    assert_response :success
    assert_nil Oauth::AccessToken.find_by_raw_token(response.parsed_body["access_token"]).audience
  end

  test "any resource but the MCP server's exact URL is refused" do
    [ "https://mcp.example.com/mcp/", "https://other.example.com/mcp", [ MCP_SERVER_URL ], "" ].each do |resource|
      get new_oauth_authorization_url(authorization_params(resource: resource))
      assert_response :bad_request, resource.inspect
    end

    configure_mcp_server nil, nil
    get new_oauth_authorization_url(authorization_params)
    assert_response :bad_request
  end

  test "a verified app asking for an unknown resource gets invalid_target at its redirect URI" do
    url = "https://claude.ai/oauth/claude-code-client-metadata"
    serve_metadata_document url, client_name: "Claude Code", redirect_uris: [ @client.redirect_uris.first ]

    get new_oauth_authorization_url(authorization_params(client_id: url, resource: "https://other.example.com/mcp"))
    assert_equal "invalid_target", Rack::Utils.parse_query(URI.parse(response.location).query)["error"]
  end

  test "revocation finds and revokes bound tokens" do
    exchange approved_code
    tokens = response.parsed_body

    post oauth_revocations_url, params: { client_id: @client.uid, token: tokens["refresh_token"] }
    assert_response :success
    assert Oauth::AccessToken.find_by_raw_token(tokens["access_token"]).revoked?
  end

  private
    def authorization_params(**overrides)
      { client_id: @client.uid, redirect_uri: @client.redirect_uris.first, response_type: "code",
        code_challenge: Oauth::Pkce.challenge_for(CODE_VERIFIER), code_challenge_method: "S256",
        resource: MCP_SERVER_URL }.merge(overrides).compact
    end

    def approved_code(**overrides)
      post oauth_authorization_url, params: authorization_params(**overrides)
      Rack::Utils.parse_query(URI.parse(response.location).query).fetch("code")
    end

    def exchange(code, **params)
      post oauth_tokens_url, params: { client_id: @client.uid, grant_type: "authorization_code", code: code,
        redirect_uri: @client.redirect_uris.first, code_verifier: CODE_VERIFIER, **params }
    end

    def refresh(refresh_token, **params)
      post oauth_tokens_url, params: { client_id: @client.uid, grant_type: "refresh_token", refresh_token: refresh_token, **params }
    end

    def assert_oauth_error(code)
      assert_response :bad_request
      assert_equal code.to_s, response.parsed_body["error"]
    end
end
