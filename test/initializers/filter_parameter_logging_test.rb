require "test_helper"

class FilterParameterLoggingTest < ActiveSupport::TestCase
  test "OAuth codes, verifiers and tokens are filtered from logs" do
    filter = ActiveSupport::ParameterFilter.new(Rails.application.config.filter_parameters)
    params = { code: "wb_ac_x", code_verifier: "v", device_code: "wb_dc_x", approval_code: "ABCD-EFGH", user_code: "ABCD-EFGH",
      refresh_token: "wb_rt_x", access_token: "wb_at_x", client_secret: "s", subject_token: "wb_at_y", client_id: "writebook-cli", code_challenge_method: "S256" }

    filtered = filter.filter(params)

    %i[ code code_verifier device_code approval_code user_code refresh_token access_token client_secret subject_token ].each do |key|
      assert_equal "[FILTERED]", filtered[key], key
    end
    assert_equal "writebook-cli", filtered[:client_id]
    assert_equal "S256", filtered[:code_challenge_method]
  end
end
