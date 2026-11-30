require "net/http"
require "resolv"

# Fetches a Client ID Metadata Document (draft-ietf-oauth-client-id-metadata-document):
# an app whose client_id is an https URL publishes its name and redirect URIs
# as JSON at that URL, instead of registering.
#
# Anyone who opens a consent page can make Writebook fetch a URL, so the fetch
# only reaches public addresses, over https, follows no redirects, takes at
# most DEADLINE from looking up the host to reading the last byte, and reads at
# most a few kilobytes.
class Oauth::ClientMetadataDocument
  class Invalid < StandardError; end

  MAXIMUM_SIZE = 5.kilobytes
  MAXIMUM_URL_LENGTH = 2000
  DEADLINE = 5.seconds
  DNS_TIMEOUT = 2.seconds
  CONNECT_TIMEOUT = 2.seconds

  NON_PUBLIC_RANGES = %w[
    0.0.0.0/8 10.0.0.0/8 100.64.0.0/10 127.0.0.0/8 169.254.0.0/16 172.16.0.0/12
    192.0.0.0/24 192.168.0.0/16 198.18.0.0/15 224.0.0.0/3
    ::/96 ::ffff:0:0/96 64:ff9b::/96 64:ff9b:1::/48 2001::/32 2002::/16 fc00::/7 fe80::/10 fec0::/10 ff00::/8
  ].map { IPAddr.new(it) }.freeze

  NETWORK_ERRORS = [ Timeout::Error, IOError, SystemCallError, SocketError, OpenSSL::SSL::SSLError,
    Net::HTTPBadResponse, Net::ProtocolError, Resolv::ResolvError ].freeze

  # Tests swap these for fakes, as no request may leave the test suite.
  mattr_accessor :http, default: Net::HTTP
  mattr_accessor :resolver, default: Resolv::DNS.new.tap { it.timeouts = DNS_TIMEOUT.to_i }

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
    elsif metadata["token_endpoint_auth_method"].present? && metadata["token_endpoint_auth_method"] != "none"
      raise Invalid, "Only public clients are supported"
    elsif !metadata["client_name"].nil? && !metadata["client_name"].is_a?(String)
      raise Invalid, "client_name must be a string"
    else
      { name: metadata["client_name"].presence, redirect_uris: metadata["redirect_uris"] }
    end
  end

  private
    # Tries each address in turn, IPv4 first, as many servers can't reach IPv6.
    def download
      addresses = public_addresses

      addresses.each do |address|
        return download_from(address)
      rescue Net::OpenTimeout, SystemCallError
        raise if address == addresses.last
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

    # The connection goes to an address checked here, so a DNS answer that
    # changes between the check and the request can't point it elsewhere.
    def public_addresses
      addresses = resolver.getaddresses(uri.hostname).map { IPAddr.new(it) }

      if addresses.empty? || addresses.any? { |address| NON_PUBLIC_RANGES.any? { it.include?(address) } }
        raise Invalid, "The document's host doesn't resolve to a public address"
      else
        addresses.partition(&:ipv4?).flatten.map(&:to_s)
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
