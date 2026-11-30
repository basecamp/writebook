require "test_helper"

class Users::ConnectedAppsControllerTest < ActionDispatch::IntegrationTest
  setup do
    sign_in :david
  end

  test "settings list the apps the user connected" do
    get edit_user_profile_path(users(:david))

    assert_response :success
    assert_select "form[action='#{user_connected_app_path(users(:david), oauth_clients(:claude))}']"
    assert_select "form[action='#{user_connected_app_path(users(:david), oauth_clients(:cursor))}']", count: 0
  end

  test "settings name an app without a name after the host it redirects to" do
    Oauth::RefreshToken.generate!(user: users(:david), scope: Oauth::Scoped::FULL, client: oauth_clients(:unnamed))

    get edit_user_profile_path(users(:david))
    assert_select "li", text: /An app at example\.com/
  end

  test "destroy disconnects the app for this user" do
    delete user_connected_app_path(users(:david), oauth_clients(:claude))
    assert_redirected_to edit_user_profile_url(users(:david))

    assert oauth_refresh_tokens(:davids_claude).reload.revoked?
    assert oauth_access_tokens(:davids_claude).reload.revoked?
    assert_not oauth_refresh_tokens(:davids).reload.revoked?

    get books_url(format: :json), headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    assert_response :unauthorized

    get edit_user_profile_path(users(:david))
    assert_select "form[action='#{user_connected_app_path(users(:david), oauth_clients(:claude))}']", count: 0
  end

  test "destroy only reaches apps the user connected" do
    delete user_connected_app_path(users(:david), oauth_clients(:cursor))
    assert_response :not_found
  end

  test "another user's apps can't be disconnected" do
    sign_in :jason

    delete user_connected_app_path(users(:david), oauth_clients(:claude))
    assert_response :forbidden
    assert_not oauth_refresh_tokens(:davids_claude).reload.revoked?
  end

  test "a bearer token can't disconnect apps" do
    sign_out

    delete user_connected_app_path(users(:david), oauth_clients(:claude)), headers: bearer_headers
    assert_response :forbidden
    assert_not oauth_refresh_tokens(:davids_claude).reload.revoked?
  end
end
