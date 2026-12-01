require "test_helper"

class Oauth::ClientsControllerTest < ActionDispatch::IntegrationTest
  test "registering a public client" do
    assert_difference -> { Oauth::Client.count }, +1 do
      register client_name: "Claude", redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ],
        grant_types: [ "authorization_code", "refresh_token" ], response_types: [ "code" ], token_endpoint_auth_method: "none"
    end
    assert_response :created

    registration = response.parsed_body
    client = Oauth::Client.find_by_client_id(registration["client_id"])
    assert_equal "Claude", client.name
    assert_equal [ "https://claude.ai/api/mcp/auth_callback" ], client.redirect_uris
    assert_equal [ "https://claude.ai/api/mcp/auth_callback" ], registration["redirect_uris"]
    assert_equal [ "authorization_code", "refresh_token" ], registration["grant_types"]
    assert_equal "none", registration["token_endpoint_auth_method"]
    assert_operator registration["client_id"].length, :>=, 32
  end

  test "registering without a name" do
    register redirect_uris: [ "https://example.com/oauth/callback" ]
    assert_response :created

    assert_nil response.parsed_body["client_name"]
    assert_nil Oauth::Client.find_by_client_id(response.parsed_body["client_id"]).name
  end

  test "loopback http redirect URIs are allowed" do
    register client_name: "Cursor", redirect_uris: [ "http://127.0.0.1:33418/callback", "http://[::1]:8080/cb", "http://localhost/cb" ]
    assert_response :created
  end

  test "Cursor's registration, with its own scheme, a web callback and a loopback one, is accepted" do
    redirect_uris = [ "cursor://anysphere.cursor-mcp/oauth/callback", "https://cursor.com/oauth/callback", "http://localhost:8787/callback" ]
    register client_name: "Cursor", redirect_uris: redirect_uris
    assert_response :created

    assert_equal redirect_uris, Oauth::Client.find_by_client_id(response.parsed_body["client_id"]).redirect_uris
  end

  test "a private-use scheme with a path is accepted" do
    register client_name: "Example", redirect_uris: [ "com.example.app:/oauth/callback" ]
    assert_response :created
  end

  test "unsafe redirect URIs are refused" do
    [
      [ "http://example.com/callback" ],
      [ "data:text/html,<script>alert(1)</script>" ],
      [ "file:///etc/passwd" ],
      [ "com.example.app:callback" ],
      [ "cursor://anysphere.cursor-mcp/oauth/callback#fragment" ],
      [ "https://example.com/callback#fragment" ],
      [ "https://user:pass@example.com/callback" ],
      [ "javascript:alert(1)" ],
      [ "https://example.com/callback", "http://example.org/callback" ],
      [],
      "https://example.com/callback"
    ].each do |redirect_uris|
      assert_no_difference -> { Oauth::Client.count } do
        register client_name: "Sketchy", redirect_uris: redirect_uris
      end

      assert_response :bad_request
      assert_equal "invalid_redirect_uri", response.parsed_body["error"], redirect_uris.inspect
    end
  end

  test "what Writebook doesn't support is substituted, and the response says what was registered" do
    [ "client_secret_basic", "client_secret_post" ].each do |token_endpoint_auth_method|
      register client_name: "A connector with a name well over forty characters", token_endpoint_auth_method: token_endpoint_auth_method,
        grant_types: [ "authorization_code", "refresh_token", "client_credentials", "urn:ietf:params:oauth:grant-type:jwt-bearer" ],
        redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ]
      assert_response :created

      registration = response.parsed_body
      assert_equal "none", registration["token_endpoint_auth_method"]
      assert_equal [ "authorization_code", "refresh_token" ], registration["grant_types"]
      assert_equal "A connector with a name well over forty", registration["client_name"]
      assert_not registration.key?("client_secret")
      assert_equal registration["client_name"], Oauth::Client.find_by_client_id(registration["client_id"]).name
    end

    register client_name: "Refresh only", grant_types: [ "refresh_token" ], redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ]
    assert_response :created
    assert_equal [ "authorization_code", "refresh_token" ], response.parsed_body["grant_types"]
  end

  test "other response types are refused" do
    assert_no_difference -> { Oauth::Client.count } do
      register client_name: "Claude", redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ], response_types: [ "token" ]
    end

    assert_response :bad_request
    assert_equal "invalid_client_metadata", response.parsed_body["error"]
  end

  test "recognized fields of the wrong type are refused, not dropped" do
    [
      { grant_types: "client_credentials" },
      { token_endpoint_auth_method: [ "client_secret_basic" ] },
      { response_types: "token" },
      { grant_types: [ { type: "authorization_code" } ] },
      { client_name: 42 },
      { client_name: { en: "Claude" } }
    ].each do |metadata|
      assert_no_difference -> { Oauth::Client.count } do
        register client_name: "Claude", redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ], **metadata
      end

      assert_response :bad_request, metadata.inspect
      assert_equal "invalid_client_metadata", response.parsed_body["error"], metadata.inspect
    end
  end

  private
    def register(**metadata)
      post oauth_clients_url, params: metadata.to_json, headers: { "Content-Type" => "application/json" }
    end
end
