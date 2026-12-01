# A third-party app, such as an MCP connector in claude.ai or ChatGPT, that
# registered itself through RFC 7591 Dynamic Client Registration. Anyone can
# register, so a client earns nothing until a user approves it on the consent
# page. Every registered client is public: it holds no secret and proves
# itself with PKCE when it redeems an authorization code. As RFC 7591 §2
# allows, registration substitutes what Writebook supports for what it
# doesn't: any token_endpoint_auth_method becomes none, grants Writebook
# doesn't issue are dropped, and a long name is cut short. The response says
# what was registered. A client may register
# without a name, and is then named after the host it redirects to.
#
# An app can also identify itself by the URL of a metadata document instead of
# registering (Oauth::Client::MetadataDocument).
#
# The CLI isn't a row. It's the built-in client Oauth::CLIENT_ID, and the
# tokens it holds have no client.
class Oauth::Client < ApplicationRecord
  include MetadataDocument

  GRANT_TYPES = %w[ authorization_code refresh_token ].freeze
  NAME_MAXIMUM_LENGTH = 40
  REGISTRATION_FIELDS = %w[ client_name token_endpoint_auth_method grant_types response_types redirect_uris ].freeze
  LOOPBACK_HOSTS = %w[ 127.0.0.1 ::1 localhost ].freeze

  # Schemes a browser runs, reads or connects with rather than handing to an
  # app, so they can't be an app's private-use scheme (RFC 8252 §7.1).
  DENIED_SCHEMES = %w[
    about blob chrome chrome-extension data file filesystem ftp http intent jar javascript
    mailto moz-extension resource sms tel view-source vbscript ws wss
  ].freeze
  REDIRECT_URIS_MAXIMUM = 10
  REDIRECT_URI_MAXIMUM_LENGTH = 2000
  UNUSED_CLIENT_LIFETIME = 30.days

  has_many :authorization_codes, class_name: "Oauth::AuthorizationCode", dependent: :delete_all
  has_many :refresh_tokens, class_name: "Oauth::RefreshToken"

  validates :uid, presence: true

  # Short, as the consent page shows it and an app picks it itself.
  normalizes :name, with: -> { it.first(NAME_MAXIMUM_LENGTH).strip.presence }
  validate :redirect_uris_are_safe

  before_validation -> { self.uid ||= SecureRandom.base58(32) }, on: :create

  # Registration is the only thing that adds clients, so it's also what
  # clears out the ones that registered and were never used.
  after_create_commit -> { self.class.prune_unused_later }

  scope :holding_access, -> do
    where(id: Oauth::RefreshToken.where(revoked_at: nil).select(:client_id))
      .or(where(id: Oauth::AuthorizationCode.where(redeemed_at: nil).select(:client_id)))
  end
  scope :trusted, -> { where.not(trusted_at: nil) }
  scope :metadata_documents, -> { where.not(metadata_expires_at: nil) }
  scope :ever_connected, -> { where(id: Oauth::RefreshToken.select(:client_id)) }
  scope :connected_by, ->(user) { where(id: user.oauth_refresh_tokens.active.select(:client_id)) }

  class << self
    def register(metadata)
      if field = malformed_registration_field(metadata)
        raise Oauth::Error.invalid_client_metadata("#{field} has the wrong type")
      elsif (Array(metadata[:response_types]) - %w[ code ]).any?
        raise Oauth::Error.invalid_client_metadata("Only the code response type is supported")
      else
        create! name: metadata[:client_name].presence, redirect_uris: metadata[:redirect_uris]
      end
    rescue ActiveRecord::RecordInvalid => invalid
      if invalid.record.errors.include?(:redirect_uris)
        raise Oauth::Error.invalid_redirect_uri(invalid.record.errors.full_messages.to_sentence)
      else
        raise Oauth::Error.invalid_client_metadata(invalid.record.errors.full_messages.to_sentence)
      end
    end

    def prune_unused_later
      Oauth::PruneClientsJob.perform_later
    end

    def prune_unused
      where.missing(:refresh_tokens).where(trusted_at: nil, created_at: ...UNUSED_CLIENT_LIFETIME.ago).destroy_all
      Oauth::AuthorizationCode.stale.delete_all
      Oauth::AccessToken.stale.delete_all
    end

    # Per client id, for every client in the relation, in one query each.
    def connected_user_counts
      Oauth::RefreshToken.active.where(client_id: select(:id)).group(:client_id).distinct.count(:user_id)
    end

    def verified_client_id?(client_id)
      client_id.is_a?(String) && trusted.exists?(uid: client_id)
    end

    def find_by_client_id(client_id)
      if client_id.is_a?(String) && client_id.present?
        find_by uid: client_id
      end
    end

    private
      # redirect_uris of the wrong type are left to the redirect URI checks,
      # which answer invalid_redirect_uri.
      def malformed_registration_field(metadata)
        %i[ client_name token_endpoint_auth_method ].find { !metadata[it].nil? && !metadata[it].is_a?(String) } ||
          %i[ grant_types response_types ].find { !metadata[it].nil? && !(metadata[it].is_a?(Array) && metadata[it].all?(String)) }
      end
  end

  def registration_response
    {
      client_id: uid,
      client_id_issued_at: created_at.to_i,
      client_name: name,
      redirect_uris: redirect_uris,
      grant_types: GRANT_TYPES,
      response_types: %w[ code ],
      token_endpoint_auth_method: "none"
    }.compact
  end

  # Where a redirect URI sends the user: its host, or the whole URI for an
  # app's own scheme, as there's no host to show.
  def self.redirect_destination(redirect_uri)
    uri = URI.parse(redirect_uri)

    if uri.scheme.in?(%w[ http https ])
      uri.host
    else
      redirect_uri
    end
  end

  def display_name
    name || "an app at #{redirect_destination}"
  end

  def redirect_destination
    self.class.redirect_destination(redirect_uris.first)
  end

  def home
    if metadata_document?
      metadata_document_host
    else
      redirect_destination
    end
  end

  def redirect_uri_registered?(redirect_uri)
    redirect_uris.include?(redirect_uri) || redirect_uris.any? { same_loopback_uri_but_port?(it, redirect_uri) }
  end

  def verified?
    trusted_at.present?
  end

  def trust
    update!(trusted_at: Time.current)
  end

  def distrust
    update!(trusted_at: nil)
  end

  def disconnect(user)
    revoke_access refresh_tokens.where(user: user), authorization_codes.where(user: user)
  end

  def disconnect_everyone
    revoke_access refresh_tokens, authorization_codes
  end


  private
    # Unredeemed codes go too, or an app holding one it was just given could
    # still exchange it.
    def revoke_access(refresh_tokens, authorization_codes)
      transaction do
        authorization_codes.where(redeemed_at: nil).delete_all
        Oauth::RefreshToken.revoke_families refresh_tokens.distinct.pluck(:family_id)
      end
    end

    def redirect_uris_are_safe
      if !redirect_uris.is_a?(Array) || redirect_uris.empty? || redirect_uris.size > REDIRECT_URIS_MAXIMUM
        errors.add :redirect_uris, "must list between 1 and #{REDIRECT_URIS_MAXIMUM} URIs"
      elsif !redirect_uris.all? { safe_redirect_uri?(it) }
        errors.add :redirect_uris, "must be https, or http to 127.0.0.1, ::1 or localhost, without a fragment"
      end
    end

    def safe_redirect_uri?(redirect_uri)
      if redirect_uri.is_a?(String) && redirect_uri.length <= REDIRECT_URI_MAXIMUM_LENGTH
        uri = URI.parse(redirect_uri)

        # An opaque URI (com.example.app:callback) has no query to put the
        # code in.
        uri.opaque.nil? && uri.fragment.nil? && uri.userinfo.nil? &&
          ((uri.scheme == "https" && uri.hostname.present?) || loopback?(uri) || private_use_scheme?(uri))
      end
    rescue URI::InvalidURIError
      false
    end

    # RFC 8252 §7.3: a native app listens on whichever loopback port is free,
    # so a loopback redirect URI matches its registration on any port.
    # Everything else must still match exactly.
    def same_loopback_uri_but_port?(registered, presented)
      if presented.is_a?(String)
        registered_uri, presented_uri = URI.parse(registered), URI.parse(presented)
        loopback?(registered_uri) && all_but_port(registered_uri) == all_but_port(presented_uri)
      end
    rescue URI::InvalidURIError
      false
    end

    # RFC 8252 §7.1: a native app, such as Cursor, may register a scheme of its
    # own, which the operating system hands to that app.
    def private_use_scheme?(uri)
      uri.scheme.present? && !uri.scheme.downcase.in?(DENIED_SCHEMES + %w[ https ])
    end

    def loopback?(uri)
      uri.scheme == "http" && uri.hostname.in?(LOOPBACK_HOSTS)
    end

    def all_but_port(uri)
      [ uri.scheme, uri.userinfo, uri.hostname, uri.path, uri.query, uri.fragment ]
    end
end
