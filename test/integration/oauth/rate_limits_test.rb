require "test_helper"

# The test cache counts nothing, so each test sets the count the cache reports.
class Oauth::RateLimitsTest < ActionDispatch::IntegrationTest
  VERIFIED_URL = "https://claude.ai/oauth/claude-code-client-metadata"

  setup do
    serve_metadata_document VERIFIED_URL, client_name: "Claude Code", redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ]
    sign_in :david
  end

  test "registration allows 10 a minute per address" do
    report_count 10
    register
    assert_response :created

    report_count 11
    register
    assert_response :too_many_requests
  end

  test "the authorization endpoint allows 10 a minute per address" do
    report_count 10
    authorize oauth_clients(:claude).uid
    assert_response :success

    report_count 11
    authorize oauth_clients(:claude).uid
    assert_response :too_many_requests
  end

  test "fetching new metadata documents is limited to 2 a minute per person, and cached ones aren't counted" do
    report_count 3
    authorize VERIFIED_URL
    assert_response :too_many_requests
    assert_empty @fake_http.connections

    report_count 2
    authorize VERIFIED_URL
    assert_response :success

    report_count 3
    authorize VERIFIED_URL
    assert_response :success
    assert_equal 1, @fake_http.connections.size
  end

  private
    def report_count(count)
      Rails.cache.stubs(:increment).returns(count)
    end

    def register
      post oauth_clients_url, params: { client_name: "New", redirect_uris: [ "https://example.com/callback" ] }.to_json,
        headers: { "Content-Type" => "application/json" }
    end

    def authorize(client_id)
      get new_oauth_authorization_url(client_id: client_id, redirect_uri: "https://claude.ai/api/mcp/auth_callback",
        response_type: "code", code_challenge: Oauth::Pkce.challenge_for("v" * 43), code_challenge_method: "S256")
    end
end
