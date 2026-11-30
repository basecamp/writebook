require "test_helper"

class Oauth::AuthorizationCodeTest < ActiveSupport::TestCase
  CODE_VERIFIER = "v" * 43

  test "the loser of two racing redemptions revokes the tokens the winner minted" do
    client = oauth_clients(:claude)
    code = Oauth::AuthorizationCode.generate!(client: client, user: users(:david), redirect_uri: client.redirect_uris.first,
      code_challenge: Oauth::Pkce.challenge_for(CODE_VERIFIER), scope: Oauth::Scoped::FULL)

    winner = Oauth::AuthorizationCode.find_by_raw_code(code.raw_code)
    loser = Oauth::AuthorizationCode.find_by_raw_code(code.raw_code)

    access_token, refresh_token = winner.redeem!(client: client, redirect_uri: client.redirect_uris.first, code_verifier: CODE_VERIFIER)

    error = assert_raises Oauth::Error do
      loser.redeem!(client: client, redirect_uri: client.redirect_uris.first, code_verifier: CODE_VERIFIER)
    end
    assert_equal :invalid_grant, error.code

    assert refresh_token.reload.revoked?
    assert access_token.reload.revoked?
  end
end
