require "test_helper"

class Accounts::OutsideAppsControllerTest < ActionDispatch::IntegrationTest
  test "index lists every outside app for administrators" do
    oauth_refresh_tokens(:davids_claude).update_column :last_used_at, 2.days.ago

    sign_in :david
    get account_outside_apps_url
    assert_response :success

    assert_select "##{dom_id(oauth_clients(:claude))}", text: /Claude\s+not verified,\s+sends people to claude.ai,\s+connected by 1 person,\s+last used 2 days ago/
    assert_select "##{dom_id(oauth_clients(:cursor))}", count: 0
    assert_select "##{dom_id(oauth_clients(:unnamed))}", count: 0

    Oauth::RefreshToken.generate!(user: users(:jason), scope: Oauth::Scoped::READ, client: oauth_clients(:unnamed)).revoke_family
    get account_outside_apps_url
    assert_select "##{dom_id(oauth_clients(:unnamed))}", text: /An app at example.com\s+not verified,.*connected by 0 people,\s+never used/m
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
