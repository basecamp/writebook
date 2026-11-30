require "test_helper"

class Oauth::OutsideAppTokenLimitsTest < ActionDispatch::IntegrationTest
  test "an outside app's token doesn't see the join link" do
    get users_url(format: :json), headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    assert_response :success
    assert_not response.parsed_body.key?("join_url")

    get users_url, headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    assert_response :success
    assert_not_includes response.body, accounts(:signal).join_code

    get users_url(format: :json), headers: bearer_headers(DAVIDS_ACCESS_TOKEN)
    assert response.parsed_body["join_url"].present?
  end

  test "an outside app's token can't change or remove people" do
    patch user_url(users(:kevin), format: :json), params: { user: { role: "administrator" } }, headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    assert_response :forbidden
    assert users(:kevin).reload.member?

    delete user_url(users(:kevin), format: :json), headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    assert_response :forbidden
    assert users(:kevin).reload.active?

    patch user_url(users(:kevin), format: :json), params: { user: { role: "administrator" } }, headers: bearer_headers(DAVIDS_ACCESS_TOKEN)
    assert users(:kevin).reload.administrator?
  end

  test "an outside app's token can't reset the join code" do
    assert_no_changes -> { accounts(:signal).reload.join_code } do
      post account_join_code_url(format: :json), headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    end
    assert_response :forbidden

    assert_changes -> { accounts(:signal).reload.join_code } do
      post account_join_code_url(format: :json), headers: bearer_headers(DAVIDS_ACCESS_TOKEN)
    end
  end

  test "an outside app's token can't change custom styles" do
    get edit_account_custom_styles_url, headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    assert_response :forbidden

    patch account_custom_styles_url, params: { account: { custom_styles: "body { display: none }" } }, headers: bearer_headers(DAVIDS_CLAUDE_ACCESS_TOKEN)
    assert_response :forbidden
    assert_nil accounts(:signal).reload.custom_styles
  end
end
