require "net/http"

# Fetches a Client ID Metadata Document (draft-ietf-oauth-client-id-metadata-document):
# an app whose client_id is an https URL publishes its name and redirect URIs
# as JSON at that URL, instead of registering.
#
# Anyone who opens a consent page can make Writebook fetch a URL, so the fetch
# only reaches public addresses, over https, follows no redirects, takes at
# most DEADLINE from looking up the host to reading the last byte, and reads at
# most a few kilobytes.
#
# Surfguard decides which addresses are public, under its strict
# :iana_special_use policy, and the connection is pinned to one of them, so a
# second DNS answer can't point it elsewhere.
class Oauth::ClientMetadataDocument
  class Invalid < StandardError; end

  MAXIMUM_SIZE = 5.kilobytes
  MAXIMUM_URL_LENGTH = 2000
  DEADLINE = 5.seconds
  CONNECT_TIMEOUT = 2.seconds

  # Not a Timeout::Error, which Resolv rescues while it waits on DNS.
  class Overrun < StandardError; end

  NETWORK_ERRORS = [ Timeout::Error, IOError, SystemCallError, SocketError, OpenSSL::SSL::SSLError,
    Net::HTTPBadResponse, Net::ProtocolError, Surfguard::Unresolvable, Overrun ].freeze

  # Tests swap this for a fake, as no request may leave the test suite.
  mattr_accessor :http, default: Net::HTTP

  attr_reader :url

  def self.url?(client_id)
    client_id.is_a?(String) && client_id.start_with?("https://")
  end

  def initialize(url)
    @url = url
  end

  # The document's client_name and redirect_uris. The redirect URIs are held
  # to the same rules as a registration's when the client is saved.
  def fetch
    @deadline = monotonic_now + DEADLINE
    metadata = parse(download)

    if metadata["client_id"] != url
      raise Invalid, "The document's client_id doesn't match its URL"
    elsif !public_client?(metadata)
      raise Invalid, "Only public clients are supported"
    elsif metadata.keys.any? { it.start_with?("client_secret") }
      raise Invalid, "A metadata document can't carry a client secret"
    elsif !grants_authorization_code?(metadata)
      raise Invalid, "The document's grant_types must include authorization_code"
    elsif !metadata["client_name"].nil? && !metadata["client_name"].is_a?(String)
      raise Invalid, "client_name must be a string"
    else
      { name: metadata["client_name"].presence, redirect_uris: metadata["redirect_uris"] }
    end
  end

  private
    # MCP SEP-3149: token_endpoint_auth_methods_supported lists every method
    # the client can use and leaves the choice to the server, so a list that
    # offers none makes a public client whatever token_endpoint_auth_method
    # prefers. Without a list the singular decides, and saying neither means
    # none (RFC 7591 §2).
    def public_client?(metadata)
      methods, method = metadata.values_at("token_endpoint_auth_methods_supported", "token_endpoint_auth_method")

      if !method.nil? && !method.is_a?(String)
        false
      elsif methods.nil?
        method.nil? || method == "none"
      elsif methods.is_a?(Array) && methods.any? && methods.all?(String)
        methods.include?("none") && (method.nil? || methods.include?(method))
      else
        false
      end
    end

    # Grants Writebook doesn't issue, such as jwt-bearer, are ignored. Saying
    # nothing means authorization_code (RFC 7591 §2).
    def grants_authorization_code?(metadata)
      grant_types = metadata["grant_types"]
      grant_types.nil? || (grant_types.is_a?(Array) && grant_types.all?(String) && grant_types.include?("authorization_code"))
    end

    # Tries each address in turn, IPv4 first, as many servers can't reach IPv6.
    def download
      # The deadline is also checked while reading; this backstops the steps
      # that can't check it, such as waiting on DNS inside Surfguard.
      Timeout.timeout(DEADLINE.to_f, Overrun) do
        addresses = public_addresses

        addresses.each do |address|
          return download_from(address)
        rescue Net::OpenTimeout, SystemCallError
          raise if address == addresses.last
        end
      end
    rescue *NETWORK_ERRORS => error
      raise Invalid, "The document couldn't be fetched: #{error.class}"
    end

    def download_from(address)
      body = +""

      http.start(uri.host, uri.port, nil, ipaddr: address, use_ssl: true, **timeouts) do |connection|
        connection.request_get(uri.request_uri, "Accept" => "application/json") do |response|
          if response.code != "200"
            raise Invalid, "The document answered #{response.code}"
          end

          response.read_body do |chunk|
            body << chunk
            raise Invalid, "The document is over #{MAXIMUM_SIZE} bytes" if body.bytesize > MAXIMUM_SIZE
            remaining_time
          end
        end
      end

      body
    end

    # The spec requires a path, and a URL with a fragment, credentials or dot
    # segments can name the same document several ways.
    def uri
      @uri ||= URI.parse(url).tap do |uri|
        unless url.length <= MAXIMUM_URL_LENGTH && uri.scheme == "https" && uri.host.present? && uri.userinfo.nil? &&
            uri.fragment.nil? && uri.path.length > 1 && uri.path.split("/").none? { it.in?(%w[ . .. ]) }
          raise Invalid, "The client_id isn't a valid metadata document URL"
        end
      end
    rescue URI::InvalidURIError
      raise Invalid, "The client_id isn't a valid URL"
    end

    # Only the addresses Surfguard admits, IPv4 first.
    def public_addresses
      addresses = Surfguard.resolve_public_ips(uri.hostname, policy: :iana_special_use)

      if addresses.empty?
        raise Invalid, "The document's host doesn't resolve to a public address"
      else
        addresses
      end
    end

    # Each step may only take what's left of the deadline, so a server that
    # trickles bytes can't hold the request open for long.
    def timeouts
      remaining = remaining_time
      { open_timeout: [ remaining, CONNECT_TIMEOUT.to_f ].min, read_timeout: remaining, write_timeout: remaining, ssl_timeout: remaining }
    end

    def remaining_time
      (@deadline - monotonic_now).tap do |remaining|
        raise Invalid, "Fetching the document took over #{DEADLINE.inspect}" unless remaining.positive?
      end
    end

    def monotonic_now
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

    def parse(body)
      metadata = JSON.parse(body)

      if metadata.is_a?(Hash)
        metadata
      else
        raise Invalid, "The document isn't a JSON object"
      end
    rescue JSON::ParserError
      raise Invalid, "The document isn't valid JSON"
    end
end
