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

    edit_welcome_page "Before removal"
    assert_response :success
    assert_equal "Before removal", leaves(:welcome_page).reload.page.body.content.to_s

    sign_in :david
    delete user_url(users(:kevin))
    delete session_url

    get book_manifest_url(books(:handbook), format: :json), headers: bearer_headers(@access_token)
    assert_response :unauthorized

    edit_welcome_page "After removal"
    assert_response :unauthorized
    assert_equal "Before removal", leaves(:welcome_page).reload.page.body.content.to_s

    post oauth_tokens_url, params: { client_id: Oauth::CLIENT_ID, grant_type: "refresh_token", refresh_token: @refresh_token }
    assert_response :bad_request
    assert_equal "invalid_grant", response.parsed_body["error"]
  end

  private
    def edit_welcome_page(body)
      patch book_page_url(books(:handbook), leaves(:welcome_page), format: :json),
        params: { page: { body: body } }, headers: bearer_headers(@access_token)
    end
end
