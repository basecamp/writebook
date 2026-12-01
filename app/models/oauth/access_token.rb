class Oauth::AccessToken < ApplicationRecord
  include Oauth::Scoped

  EXPIRES_IN = 1.hour
  RETENTION = 1.day
  EXCHANGED_EXPIRES_IN = 5.minutes
  MINIMUM_EXCHANGEABLE_LIFETIME = 10.seconds
  ACTIVITY_REFRESH_RATE = 1.hour

  belongs_to :user
  belongs_to :refresh_token, class_name: "Oauth::RefreshToken", optional: true

  validates :token_digest, presence: true, uniqueness: true

  scope :active, -> { where(revoked_at: nil).where("expires_at > ?", Time.current) }

  # Tokens bound to the MCP server (Oauth::McpServer) are only good for
  # exchanging there, never for Writebook itself.
  scope :unbound, -> { where(audience: nil) }
  scope :stale, -> { where(expires_at: ...RETENTION.ago) }

  attr_accessor :raw_token

  class << self
    def generate!(user:, scope:, refresh_token: nil, audience: nil, expires_at: EXPIRES_IN.from_now)
      raw_token = Oauth::TokenGenerator.access_token

      create!(user: user, scope: scope, refresh_token: refresh_token, audience: audience,
        token_digest: Oauth::TokenDigester.digest(raw_token), expires_at: expires_at)
          .tap { it.raw_token = raw_token }
    end

    def find_by_raw_token(raw_token)
      if raw_token.is_a?(String) && raw_token.present?
        find_by token_digest: Oauth::TokenDigester.digest(raw_token)
      end
    end

    def find_active_by_raw_token(raw_token)
      if token = find_by_raw_token(raw_token)
        token if token.active? && token.user.active?
      end
    end

    # RFC 8693: the MCP server trades a token bound to it for a short-lived
    # one it can use with Writebook's API, never with admin. The new token
    # shares the subject's refresh token, so revoking that family, disconnecting
    # the app or deactivating the user revokes it too.
    def exchange_for_mcp_server!(raw_subject_token)
      subject = find_active_by_raw_token(raw_subject_token)

      if subject.nil? || subject.audience.blank? || subject.audience != Oauth::McpServer.url
        raise Oauth::Error.invalid_grant("The subject token isn't a live token for the MCP server")
      elsif subject.expires_at < MINIMUM_EXCHANGEABLE_LIFETIME.from_now
        raise Oauth::Error.invalid_grant("The subject token expires too soon")
      elsif subject.client && !Current.account.allows_outside_app?(subject.client)
        raise Oauth::Error.invalid_grant("This Writebook doesn't allow this app")
      else
        generate! user: subject.user, scope: subject.scope_without_admin, refresh_token: subject.refresh_token,
          expires_at: [ EXCHANGED_EXPIRES_IN.from_now, subject.expires_at ].min
      end
    end
  end

  def client
    refresh_token&.client
  end

  def issued_to?(client)
    self.client == client
  end

  def expires_in
    (expires_at - Time.current).to_i
  end

  def active?
    !expired? && !revoked?
  end

  def expired?
    expires_at < Time.current
  end

  def revoked?
    revoked_at.present?
  end

  # Revoking a token bound to the MCP server also revokes what the server
  # exchanged it for: unbound tokens sharing its refresh token.
  def revoke
    transaction do
      update! revoked_at: Time.current unless revoked?

      if audience.present? && refresh_token_id
        self.class.unbound.where(refresh_token_id: refresh_token_id, revoked_at: nil).update_all(revoked_at: Time.current)
      end
    end
  end

  # Also on the refresh token, which outlives its access tokens: they're
  # deleted a day past expiry.
  def record_use
    if last_used_at.nil? || last_used_at.before?(ACTIVITY_REFRESH_RATE.ago)
      update_column :last_used_at, Time.current
      refresh_token&.update_column :last_used_at, Time.current
    end
  end
end
