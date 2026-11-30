require "test_helper"

class Oauth::TokenExchangeTest < ActionDispatch::IntegrationTest
  setup do
    configure_mcp_server
    @refresh_token = Oauth::RefreshToken.generate!(user: users(:david), scope: Oauth::Scoped::FULL,
      client: oauth_clients(:claude), audience: MCP_SERVER_URL)
    @subject = @refresh_token.issue_access_token!
  end

  test "the MCP server exchanges a bound token for a short-lived one it can use" do
    exchange @subject.raw_token
    assert_response :success

    body = response.parsed_body
    assert_equal %w[ access_token expires_in issued_token_type scope token_type ], body.keys.sort
    assert_equal "urn:ietf:params:oauth:token-type:access_token", body["issued_token_type"]
    assert_equal "Bearer", body["token_type"]
    assert_equal "read write", body["scope"]
    assert_in_delta 5.minutes, body["expires_in"], 2
    assert_equal "no-store", response.headers["Cache-Control"]

    issued = Oauth::AccessToken.find_by_raw_token(body["access_token"])
    assert_nil issued.audience
    assert_equal users(:david), issued.user
    assert_equal @refresh_token, issued.refresh_token

    get books_url(format: :json), headers: bearer_headers(body["access_token"])
    assert_response :success
  end

  test "an exchanged token never has admin, and never outlives its subject" do
    @subject.update!(scope: Oauth::Scoped::ADMIN, expires_at: 2.minutes.from_now)

    exchange @subject.raw_token
    assert_equal "read write", response.parsed_body["scope"]
    assert_in_delta 2.minutes, response.parsed_body["expires_in"], 2
  end

  test "an exchanged token is revoked with its subject's family and its user" do
    exchange @subject.raw_token
    exchanged = response.parsed_body["access_token"]

    oauth_clients(:claude).disconnect(users(:david))

    get books_url(format: :json), headers: bearer_headers(exchanged)
    assert_response :unauthorized
  end

  test "revoking the bound token revokes what it was exchanged for, and leaves the refresh token alone" do
    exchange @subject.raw_token
    exchanged = response.parsed_body["access_token"]

    post oauth_revocations_url, params: { client_id: oauth_clients(:claude).uid, token: @subject.raw_token }
    assert_response :success

    get books_url(format: :json), headers: bearer_headers(exchanged)
    assert_response :unauthorized
    assert_not @refresh_token.reload.revoked?
    assert_not oauth_access_tokens(:davids_claude).reload.revoked?
  end

  test "subjects that aren't live tokens bound to the MCP server are refused" do
    @subject.update!(expires_at: 5.seconds.from_now)
    exchange @subject.raw_token
    assert_oauth_error :invalid_grant

    other = @refresh_token.issue_access_token!
    other.update!(audience: "https://other.example.com/mcp")
    exchange other.raw_token
    assert_oauth_error :invalid_grant

    revoked = @refresh_token.issue_access_token!.tap(&:revoke)
    exchange revoked.raw_token
    assert_oauth_error :invalid_grant

    [ DAVIDS_CLAUDE_ACCESS_TOKEN, DAVIDS_ACCESS_TOKEN, "wb_at_junk", nil ].each do |token|
      exchange token
      assert_oauth_error :invalid_grant
    end
  end

  test "a subject whose app the account no longer allows is refused" do
    accounts(:signal).update_column :outside_apps, "verified"

    exchange @subject.raw_token
    assert_oauth_error :invalid_grant
  end

  test "a deactivated user's subject is refused" do
    users(:david).update_column :active, false

    exchange @subject.raw_token
    assert_oauth_error :invalid_grant
  end

  test "the MCP server must authenticate with its secret in the request body" do
    exchange @subject.raw_token, client_secret: "wrong-#{MCP_SERVER_SECRET}"
    assert_response :unauthorized
    assert_equal "invalid_client", response.parsed_body["error"]

    exchange @subject.raw_token, client_secret: nil
    assert_response :unauthorized

    exchange @subject.raw_token, client_id: oauth_clients(:claude).uid
    assert_response :unauthorized

    post oauth_tokens_url(client_secret: MCP_SERVER_SECRET), params: exchange_params(@subject.raw_token).except(:client_secret)
    assert_oauth_error :invalid_request
  end

  test "the MCP server can't exchange without MCP_SERVER_URL, or with a short secret" do
    configure_mcp_server nil, MCP_SERVER_SECRET
    exchange @subject.raw_token
    assert_response :unauthorized

    configure_mcp_server MCP_SERVER_URL, "too-short"
    exchange @subject.raw_token, client_secret: "too-short"
    assert_response :unauthorized
  end

  test "only access tokens are exchanged" do
    exchange @subject.raw_token, subject_token_type: "urn:ietf:params:oauth:token-type:refresh_token"
    assert_oauth_error :invalid_request
  end

  test "the MCP server has a budget of its own, so junk subjects don't spend the per-address one" do
    Rails.cache.stubs(:increment).returns(31)
    exchange "wb_at_junk"
    assert_oauth_error :invalid_grant

    exchange @subject.raw_token, client_secret: "wrong-#{MCP_SERVER_SECRET}"
    assert_response :too_many_requests

    Rails.cache.stubs(:increment).returns(601)
    exchange @subject.raw_token
    assert_response :too_many_requests
  end

  private
    def exchange_params(subject_token, **overrides)
      { grant_type: "urn:ietf:params:oauth:grant-type:token-exchange", client_id: "writebook-mcp-server",
        client_secret: MCP_SERVER_SECRET, subject_token: subject_token,
        subject_token_type: "urn:ietf:params:oauth:token-type:access_token" }.merge(overrides).compact
    end

    def exchange(subject_token, **overrides)
      post oauth_tokens_url, params: exchange_params(subject_token, **overrides)
    end

    def assert_oauth_error(code)
      assert_response :bad_request
      assert_equal code.to_s, response.parsed_body["error"]
    end
end
