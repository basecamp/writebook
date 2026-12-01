require "test_helper"

class Oauth::OutsideAppsPolicyTest < ActionDispatch::IntegrationTest
  VERIFIED_URL = "https://claude.ai/oauth/claude-code-client-metadata"
  UNVERIFIED_URL = "https://apps.example.com/client.json"

  setup do
    serve_metadata_document VERIFIED_URL, client_name: "Claude", redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ]
    serve_metadata_document UNVERIFIED_URL, client_name: "Example", redirect_uris: [ "https://apps.example.com/callback" ]
  end

  test "new accounts allow only verified apps" do
    assert Account.new.outside_apps_verified?
  end

  test "any allows every app" do
    assert accounts(:signal).outside_apps_any?

    register
    assert_response :created

    sign_in :david
    authorize oauth_clients(:claude).uid, "https://claude.ai/api/mcp/auth_callback"
    assert_response :success
    authorize UNVERIFIED_URL, "https://apps.example.com/callback"
    assert_response :success

    refresh oauth_clients(:claude).uid, DAVIDS_CLAUDE_REFRESH_TOKEN
    assert_response :success

    get oauth_metadata_url
    assert_equal oauth_clients_url, response.parsed_body["registration_endpoint"]
    assert response.parsed_body["client_id_metadata_document_supported"]
  end

  test "verified only allows an app an administrator trusts, and the approval page doesn't warn about it" do
    oauth_clients(:claude).trust
    accounts(:signal).update!(outside_apps: "verified")

    sign_in :david
    authorize oauth_clients(:claude).uid, "https://claude.ai/api/mcp/auth_callback"
    assert_response :success
    assert_select "#unverified", count: 0

    refresh oauth_clients(:claude).uid, DAVIDS_CLAUDE_REFRESH_TOKEN
    assert_response :success
  end

  test "verified only allows trusted apps" do
    accounts(:signal).update!(outside_apps: "verified")

    register
    assert_equal "invalid_client_metadata", response.parsed_body["error"]

    sign_in :david
    authorize VERIFIED_URL, "https://claude.ai/api/mcp/auth_callback"
    assert_response :success

    authorize UNVERIFIED_URL, "https://apps.example.com/callback"
    assert_response :forbidden
    assert_equal [ "claude.ai" ], @fake_http.connections.pluck(:host)

    authorize oauth_clients(:claude).uid, "https://claude.ai/api/mcp/auth_callback"
    assert_response :forbidden

    get new_oauth_authorization_url, params: { client_id: { a: "b" }, response_type: "code" }
    assert_response :forbidden

    refresh oauth_clients(:claude).uid, DAVIDS_CLAUDE_REFRESH_TOKEN
    assert_equal "unauthorized_client", response.parsed_body["error"]
    assert_not oauth_refresh_tokens(:davids_claude).reload.rotated?

    refresh Oauth::CLIENT_ID, DAVIDS_REFRESH_TOKEN
    assert_response :success

    get oauth_metadata_url
    assert_nil response.parsed_body["registration_endpoint"]
  end

  test "off refuses every outside app, and the CLI still works" do
    accounts(:signal).update!(outside_apps: "off")

    register
    assert_equal "invalid_client_metadata", response.parsed_body["error"]

    sign_in :david
    authorize VERIFIED_URL, "https://claude.ai/api/mcp/auth_callback"
    assert_response :forbidden
    assert_empty @fake_http.connections

    refresh oauth_clients(:claude).uid, DAVIDS_CLAUDE_REFRESH_TOKEN
    assert_equal "unauthorized_client", response.parsed_body["error"]

    refresh Oauth::CLIENT_ID, DAVIDS_REFRESH_TOKEN
    assert_response :success

    post oauth_device_authorizations_url, params: { client_id: Oauth::CLIENT_ID }
    assert_response :success

    get oauth_metadata_url
    assert_nil response.parsed_body["registration_endpoint"]
    assert_not response.parsed_body["client_id_metadata_document_supported"]
  end

  test "an app approved before outside apps were turned off can't redeem its code" do
    sign_in :david
    post oauth_authorization_url, params: authorization_params(oauth_clients(:claude).uid, "https://claude.ai/api/mcp/auth_callback")
    code = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("code")

    accounts(:signal).update!(outside_apps: "off")

    post oauth_tokens_url, params: { client_id: oauth_clients(:claude).uid, grant_type: "authorization_code", code: code,
      redirect_uri: "https://claude.ai/api/mcp/auth_callback", code_verifier: "v" * 43 }
    assert_equal "unauthorized_client", response.parsed_body["error"]
  end

  test "switching to verified only disconnects apps that aren't verified, and keeps verified ones" do
    sign_in :david
    authorize VERIFIED_URL, "https://claude.ai/api/mcp/auth_callback"
    verified = Oauth::Client.find_by_client_id(VERIFIED_URL)
    verified_token = Oauth::RefreshToken.generate!(user: users(:david), scope: Oauth::Scoped::READ, client: verified)
    pending_code = approved_code(oauth_clients(:claude).uid, "https://claude.ai/api/mcp/auth_callback")

    accounts(:signal).update!(outside_apps: "verified")

    assert oauth_refresh_tokens(:davids_claude).reload.revoked?
    assert oauth_access_tokens(:davids_claude).reload.revoked?
    assert_not Oauth::AuthorizationCode.find_by_raw_code(pending_code)
    assert_not verified_token.reload.revoked?
  end

  test "switching off disconnects every outside app and leaves the CLI alone" do
    sign_in :david
    pending_code = approved_code(oauth_clients(:claude).uid, "https://claude.ai/api/mcp/auth_callback")

    accounts(:signal).update!(outside_apps: "off")

    assert oauth_refresh_tokens(:davids_claude).reload.revoked?
    assert_not Oauth::AuthorizationCode.find_by_raw_code(pending_code)
    assert_not oauth_refresh_tokens(:davids).reload.revoked?
  end

  test "administrators change the setting on the outside apps page" do
    sign_in :david
    get account_outside_apps_url
    assert_select "input[name='account[outside_apps]'][value=any][checked]"

    patch account_outside_app_policy_url, params: { account: { outside_apps: "verified" } }
    assert_redirected_to account_outside_apps_url
    assert accounts(:signal).reload.outside_apps_verified?

    patch account_outside_app_policy_url, params: { account: { outside_apps: "everything" } }
    assert_response :unprocessable_entity
    assert accounts(:signal).reload.outside_apps_verified?
  end

  test "people who aren't administrators can't change the setting" do
    sign_in :kevin
    patch account_outside_app_policy_url, params: { account: { outside_apps: "off" } }
    assert_response :forbidden
    assert accounts(:signal).reload.outside_apps_any?
  end

  private
    def register
      post oauth_clients_url, params: { client_name: "New", redirect_uris: [ "https://example.com/callback" ] }.to_json,
        headers: { "Content-Type" => "application/json" }
    end

    def authorize(client_id, redirect_uri)
      get new_oauth_authorization_url(authorization_params(client_id, redirect_uri))
    end

    def authorization_params(client_id, redirect_uri)
      { client_id: client_id, redirect_uri: redirect_uri, response_type: "code",
        code_challenge: Oauth::Pkce.challenge_for("v" * 43), code_challenge_method: "S256" }
    end

    def approved_code(client_id, redirect_uri)
      post oauth_authorization_url, params: authorization_params(client_id, redirect_uri)
      Rack::Utils.parse_query(URI.parse(response.location).query).fetch("code")
    end

    def refresh(client_id, refresh_token)
      post oauth_tokens_url, params: { client_id: client_id, grant_type: "refresh_token", refresh_token: refresh_token }
    end
end
