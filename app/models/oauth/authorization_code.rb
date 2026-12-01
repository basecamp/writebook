# RFC 6749 §4.1 authorization codes, bound to RFC 7636 PKCE. A signed-in user
# approves a registered client on the consent page, which sends a code to the
# client's redirect URI. The client trades it at the token endpoint for the
# same token pair the device flow mints.
#
# Codes are stored as digests, last a minute, and redeem once.
class Oauth::AuthorizationCode < ApplicationRecord
  include Redemption, Oauth::Scoped

  EXPIRES_IN = 1.minute

  # Kept a day past expiry, so a redeemed code presented again is still
  # recognized as reused and revokes what it minted.
  RETENTION = 1.day

  belongs_to :client, class_name: "Oauth::Client"
  belongs_to :user
  belongs_to :refresh_token, class_name: "Oauth::RefreshToken", optional: true

  validates :code_digest, presence: true, uniqueness: true
  validates :redirect_uri, presence: true
  validates :code_challenge, format: { with: Oauth::Pkce::CHALLENGE_FORMAT }

  scope :stale, -> { where(expires_at: ...RETENTION.ago) }

  # Every sign-in, so pruning runs even where nobody registers.
  after_create_commit -> { Oauth::Client.prune_unused_later }

  attr_accessor :raw_code

  class << self
    def generate!(client:, user:, redirect_uri:, code_challenge:, scope:, audience: nil)
      raw_code = Oauth::TokenGenerator.authorization_code

      create!(client: client, user: user, redirect_uri: redirect_uri, code_challenge: code_challenge, scope: scope, audience: audience,
        code_digest: Oauth::TokenDigester.digest(raw_code), expires_at: EXPIRES_IN.from_now)
          .tap { it.raw_code = raw_code }
    end

    def find_by_raw_code(raw_code)
      if raw_code.is_a?(String) && raw_code.present?
        find_by code_digest: Oauth::TokenDigester.digest(raw_code)
      end
    end
  end

  def expired?
    expires_at < Time.current
  end

  def redeemed?
    redeemed_at.present?
  end
end
