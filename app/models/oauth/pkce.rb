# RFC 7636 Proof Key for Code Exchange, S256 only: OAuth 2.1 drops the plain
# method, which protects nothing once the authorization request is seen.
module Oauth::Pkce
  extend self

  # An S256 challenge is the unpadded base64url SHA-256 of the verifier, so
  # always 43 characters.
  CHALLENGE_FORMAT = /\A[A-Za-z0-9_-]{43}\z/
  VERIFIER_FORMAT = /\A[A-Za-z0-9._~-]{43,128}\z/

  def valid_challenge?(code_challenge)
    code_challenge.is_a?(String) && code_challenge.match?(CHALLENGE_FORMAT)
  end

  def verified?(code_verifier, code_challenge)
    code_verifier.is_a?(String) && code_verifier.match?(VERIFIER_FORMAT) &&
      ActiveSupport::SecurityUtils.secure_compare(challenge_for(code_verifier), code_challenge)
  end

  def challenge_for(code_verifier)
    Base64.urlsafe_encode64(Digest::SHA256.digest(code_verifier), padding: false)
  end
end
