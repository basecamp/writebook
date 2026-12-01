require "test_helper"

class Accounts::OutsideApps::TrustsControllerTest < ActionDispatch::IntegrationTest
  test "an administrator trusts a connected app, and it counts as verified" do
    sign_in :david
    post account_outside_app_trust_url(oauth_clients(:claude))
    assert_redirected_to account_outside_apps_url

    assert oauth_clients(:claude).reload.verified?
    assert Oauth::Client.verified_client_id?(oauth_clients(:claude).uid)

    get account_outside_apps_url
    assert_select "##{dom_id(oauth_clients(:claude))} form[action='#{account_outside_app_trust_path(oauth_clients(:claude))}'] input[name=_method][value=delete]"
  end

  test "stopping trusting an app under verified only disconnects it for everyone" do
    oauth_clients(:claude).trust
    accounts(:signal).update!(outside_apps: "verified")
    assert_not oauth_refresh_tokens(:davids_claude).reload.revoked?

    sign_in :david
    delete account_outside_app_trust_url(oauth_clients(:claude))
    assert_redirected_to account_outside_apps_url

    assert_not oauth_clients(:claude).reload.verified?
    assert oauth_refresh_tokens(:davids_claude).reload.revoked?
  end

  test "stopping trusting an app while any app is allowed keeps it connected" do
    oauth_clients(:claude).trust

    sign_in :david
    delete account_outside_app_trust_url(oauth_clients(:claude))

    assert_not oauth_clients(:claude).reload.verified?
    assert_not oauth_refresh_tokens(:davids_claude).reload.revoked?
  end

  test "only administrators, signed in with a session, can trust apps" do
    sign_in :kevin
    post account_outside_app_trust_url(oauth_clients(:claude))
    assert_response :forbidden

    post account_outside_app_trust_url(oauth_clients(:claude)), headers: bearer_headers
    assert_response :forbidden

    assert_not oauth_clients(:claude).reload.verified?
  end
end
