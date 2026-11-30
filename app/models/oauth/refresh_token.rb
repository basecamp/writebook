# Long-lived tokens used to obtain new access tokens, rotated on every use.
# Tokens minted from one another share a family_id, so detected theft can
# revoke the whole lineage at once.
#
# A token minted for a registered client refreshes only for that client. The
# CLI's tokens have no client. A token bound to the MCP server (its audience)
# stays bound through every refresh, and so do the access tokens it mints.
class Oauth::RefreshToken < ApplicationRecord
  include Oauth::Scoped, Rotation

  EXPIRES_IN = 90.days

  belongs_to :user
  belongs_to :client, class_name: "Oauth::Client", optional: true
  belongs_to :replaced_by, class_name: "Oauth::RefreshToken", optional: true
  has_many :access_tokens, class_name: "Oauth::AccessToken", dependent: :destroy

  validates :token_digest, presence: true, uniqueness: true
  validates :family_id, presence: true

  scope :active, -> { where(revoked_at: nil, rotated_at: nil).where("expires_at > ?", Time.current) }

  attr_accessor :raw_token

  class << self
    def generate!(user:, scope:, client: nil, audience: nil, family_id: nil)
      raw_token = Oauth::TokenGenerator.refresh_token

      create!(user: user, scope: scope, client: client, audience: audience, family_id: family_id || SecureRandom.uuid,
        token_digest: Oauth::TokenDigester.digest(raw_token), expires_at: EXPIRES_IN.from_now)
          .tap { it.raw_token = raw_token }
    end

    def find_by_raw_token(raw_token)
      if raw_token.is_a?(String) && raw_token.present?
        find_by token_digest: Oauth::TokenDigester.digest(raw_token)
      end
    end

    # Look up a token presented to the token endpoint and verify it, in
    # order: unknown token, another client's token, another audience,
    # expiry, revocation, deactivated user. A rotated token that has
    # since expired still reaches rotate!'s reuse adjudication — presenting
    # it is the same theft signal as presenting it fresh, and must revoke
    # the family rather than answer as a mere expiry.
    def find_presented!(raw_token, client:, audience: nil)
      refresh_token = find_by_raw_token(raw_token)

      if refresh_token.nil?
        raise Oauth::Error.invalid_grant("Invalid refresh token")
      end

      unless refresh_token.issued_to?(client)
        raise Oauth::Error.invalid_grant("Token was issued to another client")
      end

      if !audience.nil? && refresh_token.audience != audience
        raise Oauth::Error.invalid_target("Token is bound to another resource")
      end

      if refresh_token.expired? && !refresh_token.rotated?
        raise Oauth::Error.invalid_grant("Token has expired")
      end

      if refresh_token.revoked?
        raise Oauth::Error.invalid_grant("Token has been revoked")
      end

      if !refresh_token.user.active?
        raise Oauth::Error.invalid_grant("User has been deactivated")
      end

      refresh_token
    end

    def revoke_families(family_ids)
      where(family_id: family_ids, revoked_at: nil).update_all(revoked_at: Time.current, successor_raw_token: nil)

      Oauth::AccessToken.joins(:refresh_token)
        .where(oauth_refresh_tokens: { family_id: family_ids })
        .where(revoked_at: nil)
        .update_all(revoked_at: Time.current)
    end
  end

  def issue_access_token!
    Oauth::AccessToken.generate! user: user, scope: scope, refresh_token: self, audience: audience
  end

  def expired?
    expires_at < Time.current
  end

  def revoked?
    revoked_at.present?
  end

  def rotated?
    rotated_at.present?
  end

  def issued_to?(client)
    self.client == client
  end

  def revoke_family
    self.class.revoke_families(family_id)
  end
end
