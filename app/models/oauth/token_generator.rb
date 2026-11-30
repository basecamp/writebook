# Tokens carry a prefix for quick identification in logs and error reports
# without exposing their contents.
module Oauth::TokenGenerator
  extend self

  PREFIXES = {
    access_token: "wb_at_",
    refresh_token: "wb_rt_",
    device_code: "wb_dc_",
    authorization_code: "wb_ac_",
    api_token: "wb_api_"
  }.freeze

  TOKEN_BYTES = 32

  def access_token
    generate :access_token
  end

  def refresh_token
    generate :refresh_token
  end

  def device_code
    generate :device_code
  end

  def authorization_code
    generate :authorization_code
  end

  def api_token
    generate :api_token
  end

  private
    def generate(type)
      "#{PREFIXES.fetch(type)}#{SecureRandom.hex(TOKEN_BYTES)}"
    end
end
