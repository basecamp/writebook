require "test_helper"

class RemovedUserCliAccessTest < ActionDispatch::IntegrationTest
  setup do
    refresh_token = Oauth::RefreshToken.generate!(user: users(:kevin), scope: Oauth::Scoped::FULL)
    @access_token = refresh_token.issue_access_token!.raw_token
    @refresh_token = refresh_token.raw_token
  end

  test "removing a user ends their CLI sign-in" do
    get book_manifest_url(books(:handbook), format: :json), headers: bearer_headers(@access_token)
    assert_response :success

    sign_in :david
    delete user_url(users(:kevin))
    delete session_url

    get book_manifest_url(books(:handbook), format: :json), headers: bearer_headers(@access_token)
    assert_response :unauthorized

    patch book_page_url(books(:handbook), leaves(:welcome_page).leafable, format: :json),
      params: { page: { body: "Rewritten" } }, headers: bearer_headers(@access_token)
    assert_response :unauthorized
    assert_not_equal "Rewritten", leaves(:welcome_page).reload.leafable.body.content.to_s

    post oauth_tokens_url, params: { client_id: Oauth::CLIENT_ID, grant_type: "refresh_token", refresh_token: @refresh_token }
    assert_response :bad_request
    assert_equal "invalid_grant", response.parsed_body["error"]
  end
end
