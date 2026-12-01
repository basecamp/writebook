require "test_helper"

class Accounts::OutsideAppsControllerTest < ActionDispatch::IntegrationTest
  test "index lists every connected or trusted outside app for administrators" do
    sign_in :david
    get account_outside_apps_url
    assert_response :success

    assert_select "##{dom_id(oauth_clients(:claude))} small", text: "claude.ai, connected by 1 person"
    assert_select "##{dom_id(oauth_clients(:chatgpt))} small", text: "chatgpt.com"
    assert_select "##{dom_id(oauth_clients(:claude_code))} small", text: "claude.ai"

    oauth_clients(:chatgpt).distrust
    get account_outside_apps_url
    assert_select "##{dom_id(oauth_clients(:chatgpt))} form[action='#{account_outside_app_trust_path(oauth_clients(:chatgpt))}']"
    assert_select "##{dom_id(oauth_clients(:cursor))}", count: 0
    assert_select "##{dom_id(oauth_clients(:unnamed))}", count: 0

    Oauth::RefreshToken.generate!(user: users(:jason), scope: Oauth::Scoped::READ, client: oauth_clients(:unnamed)).revoke_family
    get account_outside_apps_url
    assert_select "##{dom_id(oauth_clients(:unnamed))} small", text: "example.com"
  end

  test "index is for administrators only" do
    sign_in :kevin
    get account_outside_apps_url
    assert_response :forbidden
  end

  test "index can't be reached with a bearer token" do
    get account_outside_apps_url, headers: bearer_headers
    assert_response :forbidden
  end
end
