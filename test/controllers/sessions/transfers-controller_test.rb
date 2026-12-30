require "test_helper"

class Sessions::TransfersControllerTest < ActionDispatch::IntegrationTest
  test "show renders when not signed in" do
    get session_transfer_url("some-token")

    assert_response :success
  end

  test "update establishes a session when the code is valid" do
    user = users(:david)

    put session_transfer_url(user.transfer_id)

    assert_redirected_to root_url
    assert parsed_cookies.signed[:session_token]
  end

  test "show sends someone already signed in to the root" do
    sign_in :kevin

    get session_transfer_path(users(:david).transfer_id)

    assert_redirected_to root_path
  end

  test "update keeps someone already signed in on their own account" do
    sign_in :kevin

    assert_no_difference -> { Session.count } do
      put session_transfer_path(users(:david).transfer_id)
    end

    assert_redirected_to root_path
    assert_equal users(:kevin), Session.find_by(token: parsed_cookies.signed[:session_token]).user
  end
end
