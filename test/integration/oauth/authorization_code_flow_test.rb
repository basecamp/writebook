require "test_helper"

class Oauth::AuthorizationCodeFlowTest < ActionDispatch::IntegrationTest
  CODE_VERIFIER = "a-verifier-that-is-at-least-forty-three-characters-long"
  REDIRECT_URI = "https://claude.ai/api/mcp/auth_callback"
  VERIFIED_URL = "https://claude.ai/oauth/claude-code-client-metadata"

  setup do
    @client = oauth_clients(:claude)
  end

  test "an app connects through the whole flow" do
    sign_in :david
    get new_oauth_authorization_url(authorization_params)
    assert_response :success
    assert_select "h1", text: "Connect an app?"
    assert_select "#app_name", text: /\AThe app calls itself\s+“Claude”\z/
    assert_select "#redirect_host", text: "claude.ai"
    assert_select "input[name=access][value='read'][checked]"
    assert_select "input[name=access][value='read write']:not([checked])"

    post oauth_authorization_url, params: authorization_params(access: "read write")
    code = code_from_redirect
    assert_match(/\Awb_ac_/, code)
    assert_equal "xyz", redirect_params["state"]

    exchange code
    assert_response :success

    tokens = response.parsed_body
    assert_match(/\Awb_at_/, tokens["access_token"])
    assert_match(/\Awb_rt_/, tokens["refresh_token"])
    assert_equal "Bearer", tokens["token_type"]
    assert_equal "read write", tokens["scope"]
    assert_equal @client, Oauth::RefreshToken.find_by_raw_token(tokens["refresh_token"]).client

    post books_url, params: { book: { title: "From Claude" } }, headers: bearer_headers(tokens["access_token"])
    assert_response :redirect

    post oauth_tokens_url, params: { client_id: @client.uid, grant_type: "refresh_token", refresh_token: tokens["refresh_token"] }
    assert_response :success
    assert_equal "read write", response.parsed_body["scope"]
  end

  test "signing in comes first, then the consent page" do
    get new_oauth_authorization_url(authorization_params)
    assert_redirected_to new_session_url

    post session_url, params: { email_address: users(:david).email_address, password: "secret123456" }
    assert_redirected_to new_oauth_authorization_url(authorization_params)
  end

  test "an unknown client or an unregistered redirect URI shows an error and never redirects" do
    [
      authorization_params(client_id: "unknown"),
      authorization_params(redirect_uri: "https://example.com/callback"),
      authorization_params(redirect_uri: "#{REDIRECT_URI}/extra"),
      authorization_params(redirect_uri: nil)
    ].each do |params|
      get new_oauth_authorization_url(params)
      assert_response :bad_request
      assert_select "h1", text: "Can't connect this app"

      sign_in :david

      get new_oauth_authorization_url(params)
      assert_response :bad_request

      assert_no_difference -> { Oauth::AuthorizationCode.count } do
        post oauth_authorization_url, params: params
      end
      assert_response :bad_request

      delete oauth_authorization_url, params: params
      assert_response :bad_request

      sign_out
    end
  end

  test "a request without S256 PKCE from an unverified app shows an error page" do
    sign_in :david

    malformed_requests.each do |params|
      get new_oauth_authorization_url(params)
      assert_response :bad_request

      assert_no_difference -> { Oauth::AuthorizationCode.count } do
        post oauth_authorization_url, params: params
      end
      assert_response :bad_request
    end
  end

  test "a malformed request from a verified app is refused at its redirect URI" do
    serve_metadata_document VERIFIED_URL, client_name: "Claude Code", redirect_uris: [ REDIRECT_URI ]
    sign_in :david

    malformed_requests.each do |params|
      get new_oauth_authorization_url(params.merge(client_id: VERIFIED_URL))
      assert_equal "invalid_request", redirect_params["error"]
      assert_equal "xyz", redirect_params["state"]
    end

    get new_oauth_authorization_url(authorization_params(client_id: VERIFIED_URL, response_type: "token"))
    assert_equal "unsupported_response_type", redirect_params["error"]

    get new_oauth_authorization_url(authorization_params(client_id: VERIFIED_URL, scope: "superuser"))
    assert_equal "invalid_scope", redirect_params["error"]
  end

  test "an app's own scheme shows in full on the consent page, matches exactly, and gets the code" do
    @client = oauth_clients(:cursor)
    @client.update!(redirect_uris: [ "cursor://anysphere.cursor-mcp/oauth/callback" ])
    redirect_uri = "cursor://anysphere.cursor-mcp/oauth/callback"

    sign_in :david
    get new_oauth_authorization_url(authorization_params(redirect_uri: redirect_uri))
    assert_response :success
    assert_select "#redirect_host", text: redirect_uri

    get new_oauth_authorization_url(authorization_params(redirect_uri: "cursor://anysphere.cursor-mcp/other"))
    assert_response :bad_request

    post oauth_authorization_url, params: authorization_params(redirect_uri: redirect_uri)
    assert response.location.start_with?("#{redirect_uri}?")

    exchange code_from_redirect, redirect_uri: redirect_uri
    assert_response :success
  end

  test "a loopback redirect URI may use any port, and the code exchange needs that same URI" do
    @client = oauth_clients(:cursor)
    redirect_uri = "http://127.0.0.1:51234/callback"

    sign_in :david
    get new_oauth_authorization_url(authorization_params(redirect_uri: redirect_uri))
    assert_response :success

    post oauth_authorization_url, params: authorization_params(redirect_uri: redirect_uri)
    code = code_from_redirect
    assert response.location.start_with?("#{redirect_uri}?")

    exchange code, redirect_uri: "http://127.0.0.1:33418/callback"
    assert_oauth_error :invalid_grant

    exchange code, redirect_uri: redirect_uri
    assert_response :success
  end

  test "a loopback redirect URI must match its registration in everything but the port" do
    @client = oauth_clients(:cursor)
    sign_in :david

    [
      "http://127.0.0.1:51234/other",
      "http://localhost:51234/callback",
      "http://[::1]:51234/callback",
      "https://127.0.0.1:51234/callback",
      "http://127.0.0.1:51234/callback?extra=1",
      "http://127.0.0.1:51234/callback#fragment"
    ].each do |redirect_uri|
      get new_oauth_authorization_url(authorization_params(redirect_uri: redirect_uri))
      assert_response :bad_request, redirect_uri
    end
  end

  test "an https redirect URI must match exactly, port included" do
    sign_in :david

    get new_oauth_authorization_url(authorization_params(redirect_uri: "https://claude.ai:8443/api/mcp/auth_callback"))
    assert_response :bad_request

    @client = oauth_clients(:cursor)
    get new_oauth_authorization_url(authorization_params(redirect_uri: "https://cursor.com:444/oauth/callback"))
    assert_response :bad_request
  end

  test "an app identified by a metadata document on a recognized host is shown as verified, and still asks" do
    url = "https://claude.ai/oauth/claude-code-client-metadata"
    serve_metadata_document url, client_name: "Claude", redirect_uris: [ REDIRECT_URI ]
    @client = Oauth::Client.new(uid: url)

    sign_in :david
    get new_oauth_authorization_url(authorization_params)
    assert_response :success
    assert_select "#verified", text: /Verified: this app's details come from claude.ai/
    assert_no_match(/the app picked this name itself/, response.body)

    post oauth_authorization_url, params: authorization_params(access: "read write")
    exchange code_from_redirect
    assert_response :success
    assert_equal url, Oauth::RefreshToken.find_by_raw_token(response.parsed_body["refresh_token"]).client.uid
  end

  test "an app identified by a metadata document elsewhere, or registered, is not shown as verified" do
    url = "https://apps.example.com/client.json"
    serve_metadata_document url, client_name: "Example", redirect_uris: [ "https://apps.example.com/callback" ]

    sign_in :david
    get new_oauth_authorization_url(authorization_params(client_id: url, redirect_uri: "https://apps.example.com/callback"))
    assert_response :success
    assert_select "#verified", count: 0
    assert_match(/the app picked this name itself/, response.body)

    get new_oauth_authorization_url(authorization_params)
    assert_select "#verified", count: 0
    assert_match(/the app picked this name itself/, response.body)
  end

  test "an app whose metadata document can't be fetched gets the error page, and isn't fetched again for a while" do
    cache_before, Rails.cache = Rails.cache, ActiveSupport::Cache::MemoryStore.new

    sign_in :david
    get new_oauth_authorization_url(authorization_params(client_id: "https://claude.ai/missing"))
    assert_response :bad_request

    get new_oauth_authorization_url(authorization_params(client_id: "https://claude.ai/missing"))
    assert_response :bad_request
    assert_equal 1, @fake_http.connections.size

    travel 6.minutes
    get new_oauth_authorization_url(authorization_params(client_id: "https://claude.ai/missing"))
    assert_equal 2, @fake_http.connections.size
  ensure
    Rails.cache = cache_before
  end

  test "a verified app that changed its redirect URI is checked against its new document once the cached copy is stale" do
    serve_metadata_document VERIFIED_URL, client_name: "Claude Code", redirect_uris: [ "https://claude.ai/old" ]
    sign_in :david
    get new_oauth_authorization_url(authorization_params(client_id: VERIFIED_URL, redirect_uri: "https://claude.ai/old"))
    assert_response :success

    serve_metadata_document VERIFIED_URL, client_name: "Claude Code", redirect_uris: [ "https://claude.ai/new" ]
    get new_oauth_authorization_url(authorization_params(client_id: VERIFIED_URL, redirect_uri: "https://claude.ai/new"))
    assert_response :bad_request

    travel 2.hours
    get new_oauth_authorization_url(authorization_params(client_id: VERIFIED_URL, redirect_uri: "https://claude.ai/new"))
    assert_response :success
  end

  test "a metadata document is only fetched for a signed-in user" do
    url = "https://claude.ai/oauth/claude-code-client-metadata"
    serve_metadata_document url, client_name: "Claude", redirect_uris: [ REDIRECT_URI ]

    get new_oauth_authorization_url(authorization_params(client_id: url))
    assert_redirected_to new_session_url
    assert_empty @fake_http.connections

    sign_in :david
    get new_oauth_authorization_url(authorization_params(client_id: url))
    assert_response :success
    assert_equal 1, @fake_http.connections.size

    sign_out
    get new_oauth_authorization_url(authorization_params(client_id: url, redirect_uri: "https://example.com/callback"))
    assert_response :bad_request
  end

  test "an app without a name is named after the host it redirects to" do
    @client = oauth_clients(:unnamed)

    sign_in :david
    get new_oauth_authorization_url(authorization_params(redirect_uri: "https://example.com/oauth/callback"))
    assert_response :success
    assert_select "#app_name", text: "The app didn't give a name."
  end

  test "an unsupported response type or scope from an unverified app shows an error page" do
    sign_in :david

    get new_oauth_authorization_url(authorization_params(response_type: "token"))
    assert_response :bad_request

    get new_oauth_authorization_url(authorization_params(response_type: nil))
    assert_response :bad_request

    get new_oauth_authorization_url(authorization_params(scope: "superuser"))
    assert_response :bad_request
  end

  test "denying sends access_denied back with the state" do
    sign_in :david

    assert_no_difference -> { Oauth::AuthorizationCode.count } do
      delete oauth_authorization_url, params: authorization_params
    end
    assert_equal "access_denied", redirect_params["error"]
    assert_equal "xyz", redirect_params["state"]
    assert response.location.start_with?("#{REDIRECT_URI}?")
  end

  test "a bearer token cannot approve, a browser session can" do
    [ DAVIDS_ACCESS_TOKEN, DAVIDS_CLAUDE_ACCESS_TOKEN ].each do |token|
      get new_oauth_authorization_url(authorization_params), headers: bearer_headers(token)
      assert_response :forbidden

      assert_no_difference -> { Oauth::AuthorizationCode.count } do
        post oauth_authorization_url, params: authorization_params, headers: bearer_headers(token)
      end
      assert_response :forbidden
    end

    post oauth_authorization_url, params: authorization_params, headers: bearer_headers(KEVINS_READ_ONLY_ACCESS_TOKEN)
    assert_response :forbidden

    sign_in :david
    post oauth_authorization_url, params: authorization_params
    assert code_from_redirect
  end

  test "an app gets read-only access unless the user picks more" do
    sign_in :david

    post oauth_authorization_url, params: authorization_params
    exchange code_from_redirect
    assert_equal "read", response.parsed_body["scope"]

    post oauth_authorization_url, params: authorization_params(access: "admin")
    exchange code_from_redirect
    assert_equal "read", response.parsed_body["scope"]
  end

  test "an app asking to read only is only offered read-only, and gets no more" do
    sign_in :david
    get new_oauth_authorization_url(authorization_params(scope: "read"))
    assert_select "input[name=access]", count: 1
    assert_select "input[name=access][value='read']"

    post oauth_authorization_url, params: authorization_params(scope: "read", access: "read write")
    exchange code_from_redirect
    assert_response :success

    tokens = response.parsed_body
    assert_equal "read", tokens["scope"]

    get books_url(format: :json), headers: bearer_headers(tokens["access_token"])
    assert_response :success

    post books_url, params: { book: { title: "Nope" } }, headers: bearer_headers(tokens["access_token"])
    assert_response :forbidden

    post oauth_tokens_url, params: { client_id: @client.uid, grant_type: "refresh_token", refresh_token: tokens["refresh_token"] }
    assert_equal "read", response.parsed_body["scope"]
  end

  test "a code is refused with the wrong verifier, client or redirect URI" do
    code = approved_code

    exchange code, code_verifier: "b" * 43
    assert_oauth_error :invalid_grant

    exchange code, code_verifier: nil
    assert_oauth_error :invalid_grant

    exchange code, client_id: oauth_clients(:cursor).uid
    assert_oauth_error :invalid_grant

    exchange code, client_id: Oauth::CLIENT_ID
    assert_oauth_error :invalid_grant

    exchange code, redirect_uri: "https://claude.ai/other"
    assert_oauth_error :invalid_grant

    exchange code, client_id: "unknown"
    assert_response :unauthorized
    assert_equal "invalid_client", response.parsed_body["error"]

    exchange code
    assert_response :success
  end

  test "a reused code is refused and revokes the tokens its first use minted" do
    code = approved_code

    exchange code
    assert_response :success
    tokens = response.parsed_body

    exchange code
    assert_oauth_error :invalid_grant

    assert Oauth::RefreshToken.find_by_raw_token(tokens["refresh_token"]).revoked?
    get books_url(format: :json), headers: bearer_headers(tokens["access_token"])
    assert_response :unauthorized
  end

  test "an expired code is refused" do
    code = approved_code

    travel 2.minutes

    assert_no_difference -> { Oauth::RefreshToken.count } do
      exchange code
    end
    assert_oauth_error :invalid_grant
  end

  test "a code approved before the user was deactivated is refused" do
    code = approved_code(:kevin)

    users(:kevin).deactivate

    assert_no_difference -> { Oauth::RefreshToken.count } do
      exchange code
    end
    assert_oauth_error :invalid_grant
  end

  test "a deactivated user's app tokens stop working" do
    users(:david).deactivate

    get books_url(format: :json), headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    assert_response :unauthorized

    post oauth_tokens_url, params: { client_id: @client.uid, grant_type: "refresh_token", refresh_token: DAVIDS_CLAUDE_REFRESH_TOKEN }
    assert_oauth_error :invalid_grant
  end

  test "a registered client can't use the device flow" do
    post oauth_device_authorizations_url, params: { client_id: @client.uid }
    assert_oauth_error :unauthorized_client

    post oauth_tokens_url, params: { client_id: @client.uid, grant_type: Oauth::DEVICE_CODE_GRANT_TYPE, device_code: "wb_dc_x" }
    assert_oauth_error :unauthorized_client
  end

  private
    def authorization_params(**overrides)
      {
        client_id: @client.uid,
        redirect_uri: REDIRECT_URI,
        response_type: "code",
        code_challenge: Oauth::Pkce.challenge_for(CODE_VERIFIER),
        code_challenge_method: "S256",
        state: "xyz"
      }.merge(overrides).compact
    end

    def malformed_requests
      [
        authorization_params(code_challenge: nil),
        authorization_params(code_challenge_method: "plain"),
        authorization_params(code_challenge_method: nil),
        authorization_params(code_challenge: "too-short")
      ]
    end

    def approved_code(user = :david)
      sign_in user
      post oauth_authorization_url, params: authorization_params
      code_from_redirect
    end

    def code_from_redirect
      assert_response :redirect
      redirect_params.fetch("code")
    end

    def redirect_params
      Rack::Utils.parse_query(URI.parse(response.location).query)
    end

    def exchange(code, **overrides)
      post oauth_tokens_url, params: {
        client_id: @client.uid, grant_type: "authorization_code", code: code,
        redirect_uri: REDIRECT_URI, code_verifier: CODE_VERIFIER
      }.merge(overrides).compact
    end

    def assert_oauth_error(code)
      assert_response :bad_request
      assert_equal code.to_s, response.parsed_body["error"]
    end
end
