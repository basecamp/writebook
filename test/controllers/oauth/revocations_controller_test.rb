require "test_helper"

class Oauth::RevocationsControllerTest < ActionDispatch::IntegrationTest
  test "revoking a refresh token kills its whole family" do
    post oauth_revocations_url, params: { client_id: Oauth::CLIENT_ID, token: DAVIDS_REFRESH_TOKEN }
    assert_response :success

    assert oauth_refresh_tokens(:davids).reload.revoked?
    assert oauth_access_tokens(:davids).reload.revoked?
  end

  test "revoking an access token leaves the refresh token alone" do
    post oauth_revocations_url, params: { client_id: Oauth::CLIENT_ID, token: DAVIDS_ACCESS_TOKEN }
    assert_response :success

    assert oauth_access_tokens(:davids).reload.revoked?
    assert_not oauth_refresh_tokens(:davids).reload.revoked?
  end

  test "revoking an API token deletes it and nothing else" do
    assert_difference -> { ApiToken.count }, -1 do
      post oauth_revocations_url, params: { client_id: Oauth::CLIENT_ID, token: KEVINS_API_TOKEN }
    end
    assert_response :success

    get books_url(format: :json), headers: bearer_headers(KEVINS_API_TOKEN)
    assert_response :unauthorized
    assert_not oauth_refresh_tokens(:kevins_read_only).reload.revoked?
  end

  test "an unknown token still answers 200" do
    post oauth_revocations_url, params: { client_id: Oauth::CLIENT_ID, token: "wb_rt_nonsense" }
    assert_response :success
  end
end
