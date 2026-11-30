# Token-endpoint redemption of an authorization code: it must come back from
# the client it was issued to, with the redirect URI it was sent to and the
# verifier for its PKCE challenge, and for the resource it was bound to, if
# the request names one.
module Oauth::AuthorizationCode::Redemption
  def redeem!(client:, redirect_uri:, code_verifier:, audience: nil)
    verify_presentation! client: client, redirect_uri: redirect_uri, code_verifier: code_verifier, audience: audience

    # RFC 6749 §4.1.2: a code presented twice has leaked, so the tokens its
    # first redemption minted are revoked. This runs after the presentation
    # checks, so only the holder of the PKCE verifier can set it off.
    if redeemed?
      refuse_reuse
    end

    if expired?
      raise Oauth::Error.invalid_grant("Authorization code has expired")
    end

    unless user.active?
      raise Oauth::Error.invalid_grant("User has been deactivated")
    end

    mint_tokens || refuse_reuse
  end

  private
    def verify_presentation!(client:, redirect_uri:, code_verifier:, audience:)
      if self.client != client
        raise Oauth::Error.invalid_grant("Authorization code was issued to another client")
      end

      if self.redirect_uri != redirect_uri
        raise Oauth::Error.invalid_grant("Redirect URI doesn't match the authorization request")
      end

      unless Oauth::Pkce.verified?(code_verifier, code_challenge)
        raise Oauth::Error.invalid_grant("Code verifier doesn't match the code challenge")
      end

      if !audience.nil? && self.audience != audience
        raise Oauth::Error.invalid_target("Authorization code is bound to another resource")
      end
    end

    def refuse_reuse
      reload.refresh_token&.revoke_family
      raise Oauth::Error.invalid_grant("Authorization code has already been used")
    end

    # Returns nil when a racing redemption claimed the code first. The
    # transaction has ended by then, so revoking the winner's tokens isn't
    # rolled back with it.
    def mint_tokens
      transaction do
        if claim
          refresh_token = Oauth::RefreshToken.generate!(user: user, scope: scope, client: client, audience: audience)
          update_column :refresh_token_id, refresh_token.id
          [ refresh_token.issue_access_token!, refresh_token ]
        end
      end
    end

    # UPDATE WHERE redeemed_at IS NULL, so two racing exchanges can't both
    # mint tokens.
    def claim
      self.class.where(id: id, redeemed_at: nil).update_all(redeemed_at: Time.current) == 1
    end
end
