require "test_helper"

class Oauth::AdminScopeTest < ActionDispatch::IntegrationTest
  test "a token without the admin scope can't manage people or settings, and doesn't see the join link" do
    [ DAVIDS_ACCESS_TOKEN, DAVIDS_CLAUDE_ACCESS_TOKEN ].each do |token|
      get users_url(format: :json), headers: bearer_headers(token)
      assert_response :success
      assert_not response.parsed_body.key?("join_url")

      get users_url, headers: bearer_headers(token)
      assert_not_includes response.body, accounts(:signal).join_code

      patch user_url(users(:kevin), format: :json), params: { user: { role: "administrator" } }, headers: bearer_headers(token)
      assert_insufficient_scope
      assert users(:kevin).reload.member?

      delete user_url(users(:kevin), format: :json), headers: bearer_headers(token)
      assert_insufficient_scope
      assert users(:kevin).reload.active?

      assert_no_changes -> { accounts(:signal).reload.join_code } do
        post account_join_code_url(format: :json), headers: bearer_headers(token)
      end
      assert_insufficient_scope

      patch account_custom_styles_url, params: { account: { custom_styles: "body { display: none }" } }, headers: bearer_headers(token)
      assert_insufficient_scope
      assert_nil accounts(:signal).reload.custom_styles
    end
  end

  test "a CLI or app token with the admin scope manages people and settings" do
    [ nil, oauth_clients(:claude) ].each do |client|
      token = admin_token(client)

      get users_url(format: :json), headers: bearer_headers(token)
      assert_equal join_url(accounts(:signal).reload.join_code), response.parsed_body["join_url"]

      patch user_url(users(:kevin), format: :json), params: { user: { role: "administrator" } }, headers: bearer_headers(token)
      assert users(:kevin).reload.administrator?
      users(:kevin).update!(role: "member")

      assert_changes -> { accounts(:signal).reload.join_code } do
        post account_join_code_url(format: :json), headers: bearer_headers(token)
      end
      assert_response :success
    end
  end

  test "a browser session sees the join link and manages people as before" do
    sign_in :david
    get users_url(format: :json)
    assert response.parsed_body["join_url"].present?

    patch user_url(users(:kevin), format: :json), params: { user: { role: "administrator" } }
    assert users(:kevin).reload.administrator?
  end

  test "the admin scope is kept on refresh" do
    refresh_token = Oauth::RefreshToken.generate!(user: users(:david), scope: Oauth::Scoped::ADMIN)

    post oauth_tokens_url, params: { client_id: Oauth::CLIENT_ID, grant_type: "refresh_token", refresh_token: refresh_token.raw_token }
    assert_equal "read write admin", response.parsed_body["scope"]
  end

  test "asking for admin implies write, and unknown scopes are refused" do
    assert_equal Oauth::Scoped::ADMIN, Oauth::AccessToken.normalize_scope("read write admin")
    assert_equal Oauth::Scoped::ADMIN, Oauth::AccessToken.normalize_scope("admin")
    assert_equal Oauth::Scoped::FULL, Oauth::AccessToken.normalize_scope("")
    assert_raises(Oauth::Error) { Oauth::AccessToken.normalize_scope("read superuser") }
  end

  test "the device flow offers admin to administrators, unticked, as anyone can start one and send an admin the link" do
    grant = requested_grant

    sign_in :david
    get oauth_device_verification_url(user_code: grant.user_code)
    assert_select "input[type=checkbox][name=admin]:not([checked])"

    patch oauth_device_verification_url, params: { user_code: grant.user_code, initiation_confirmed: "1", admin: "1" }
    assert_equal Oauth::Scoped::ADMIN, grant.reload.scope

    unticked = requested_grant
    patch oauth_device_verification_url, params: { user_code: unticked.user_code, initiation_confirmed: "1", admin: "0" }
    assert_equal Oauth::Scoped::FULL, unticked.reload.scope
  end

  test "the device flow never grants admin to someone who can't administer" do
    grant = requested_grant

    sign_in :kevin
    get oauth_device_verification_url(user_code: grant.user_code)
    assert_select "input[name=admin]", count: 0

    patch oauth_device_verification_url, params: { user_code: grant.user_code, initiation_confirmed: "1", admin: "1" }
    assert_equal Oauth::Scoped::FULL, grant.reload.scope
  end

  test "the consent page offers admin to administrators, unticked, and grants it only when ticked" do
    sign_in :david
    get new_oauth_authorization_url(authorization_params)
    assert_select "input[type=checkbox][name=admin]:not([checked])"

    assert_equal "read write admin", exchanged_scope(access: "read write", admin: "1")
    assert_equal "read write", exchanged_scope(access: "read write")
    assert_equal "read", exchanged_scope(access: "read", admin: "1")
  end

  test "the consent page never grants admin to someone who can't administer, or to an app that didn't ask" do
    sign_in :kevin
    get new_oauth_authorization_url(authorization_params)
    assert_select "input[name=admin]", count: 0
    assert_equal "read write", exchanged_scope(access: "read write", admin: "1")

    sign_in :david
    get new_oauth_authorization_url(authorization_params(scope: "read write"))
    assert_select "input[name=admin]", count: 0
    assert_equal "read write", exchanged_scope(scope: "read write", access: "read write", admin: "1")
  end

  private
    def admin_token(client)
      Oauth::RefreshToken.generate!(user: users(:david), scope: Oauth::Scoped::ADMIN, client: client).issue_access_token!.raw_token
    end

    def assert_insufficient_scope
      assert_response :forbidden
      assert_equal 'Bearer error="insufficient_scope", scope="read write admin"', response.headers["WWW-Authenticate"]
    end

    def requested_grant
      post oauth_device_authorizations_url, params: { client_id: Oauth::CLIENT_ID, scope: "read write admin" }
      Oauth::DeviceGrant.find_by_raw_device_code(response.parsed_body["device_code"])
    end

    def authorization_params(**overrides)
      client = oauth_clients(:claude)
      { client_id: client.uid, redirect_uri: client.redirect_uris.first, response_type: "code", scope: "read write admin",
        code_challenge: Oauth::Pkce.challenge_for("v" * 43), code_challenge_method: "S256" }.merge(overrides)
    end

    def exchanged_scope(**params)
      post oauth_authorization_url, params: authorization_params(**params)
      code = Rack::Utils.parse_query(URI.parse(response.location).query).fetch("code")

      client = oauth_clients(:claude)
      post oauth_tokens_url, params: { client_id: client.uid, grant_type: "authorization_code", code: code,
        redirect_uri: client.redirect_uris.first, code_verifier: "v" * 43 }
      response.parsed_body.fetch("scope")
    end
end
