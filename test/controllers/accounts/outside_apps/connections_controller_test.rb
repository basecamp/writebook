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
    assert_equal 0, oauth_clients(:claude).connected_users_count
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
end
