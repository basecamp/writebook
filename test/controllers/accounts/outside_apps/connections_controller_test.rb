require "test_helper"

class Accounts::OutsideApps::ConnectionsControllerTest < ActionDispatch::IntegrationTest
  test "destroy disconnects the app for everyone who connected it" do
    jasons = Oauth::RefreshToken.generate!(user: users(:jason), scope: Oauth::Scoped::READ, client: oauth_clients(:claude))
    jasons_access_token = jasons.issue_access_token!

    sign_in :david
    delete account_outside_app_connections_url(oauth_clients(:claude))
    assert_redirected_to account_outside_apps_url

    assert oauth_refresh_tokens(:davids_claude).reload.revoked?
    assert oauth_access_tokens(:davids_claude).reload.revoked?
    assert jasons.reload.revoked?
    assert jasons_access_token.reload.revoked?
    assert_not oauth_refresh_tokens(:davids).reload.revoked?
    assert_empty Oauth::Client.where(id: oauth_clients(:claude)).connected_user_counts
  end

  test "destroy is for administrators only" do
    sign_in :kevin
    delete account_outside_app_connections_url(oauth_clients(:claude))
    assert_response :forbidden
    assert_not oauth_refresh_tokens(:davids_claude).reload.revoked?

    delete account_outside_app_connections_url(oauth_clients(:claude)), headers: bearer_headers
    assert_response :forbidden
    assert_not oauth_refresh_tokens(:davids_claude).reload.revoked?
  end

  test "codes approved before disconnecting for everyone can't be exchanged after" do
    jasons_code = approve_code(:jason)
    davids_code = approve_code(:david)

    delete account_outside_app_connections_url(oauth_clients(:claude))

    assert_code_refused jasons_code
    assert_code_refused davids_code
  end

  private
    def approve_code(user)
      client = oauth_clients(:claude)
      sign_in user
      post oauth_authorization_url, params: { client_id: client.uid, redirect_uri: client.redirect_uris.first, response_type: "code",
        code_challenge: Oauth::Pkce.challenge_for("v" * 43), code_challenge_method: "S256" }
      Rack::Utils.parse_query(URI.parse(response.location).query).fetch("code")
    end

    def assert_code_refused(code)
      client = oauth_clients(:claude)
      post oauth_tokens_url, params: { client_id: client.uid, grant_type: "authorization_code", code: code,
        redirect_uri: client.redirect_uris.first, code_verifier: "v" * 43 }
      assert_response :bad_request
      assert_equal "invalid_grant", response.parsed_body["error"]
    end
end
