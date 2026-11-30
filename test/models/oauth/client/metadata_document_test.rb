require "test_helper"

class Oauth::Client::MetadataDocumentTest < ActiveSupport::TestCase
  URL = "https://claude.ai/oauth/claude-code-client-metadata"
  REDIRECT_URIS = [ "http://localhost/callback", "https://claude.ai/api/mcp/auth_callback" ]

  test "a valid document provisions a verified client, cached until it goes stale" do
    serve_metadata_document URL, client_name: "Claude Code", redirect_uris: REDIRECT_URIS

    client = Oauth::Client.resolve(URL)
    assert client.persisted?
    assert client.verified?
    assert_equal "Claude Code", client.name
    assert_equal REDIRECT_URIS, client.redirect_uris
    assert_equal "claude.ai", client.metadata_document_host

    connection = @fake_http.connections.sole
    assert_equal "claude.ai", connection[:host]
    assert_equal "160.79.104.10", connection[:ipaddr]
    assert_nil connection[:proxy]
    assert connection[:use_ssl]

    serve_metadata_document URL, client_name: "Renamed", redirect_uris: REDIRECT_URIS
    assert_equal client, Oauth::Client.resolve(URL)
    assert_equal "Claude Code", client.reload.name
    assert_equal 1, @fake_http.connections.size

    travel 2.hours
    assert_equal "Renamed", Oauth::Client.resolve(URL).name
  end

  test "IPv4 addresses are tried first, then each address in turn until one connects" do
    serve_metadata_document URL, redirect_uris: REDIRECT_URIS
    resolve_hosts_to "2607:6bc0::10", "160.79.104.10"

    assert Oauth::Client.resolve(URL)
    assert_equal [ "160.79.104.10" ], @fake_http.connections.pluck(:ipaddr)

    travel 2.hours
    @fake_http.connections.clear
    @fake_http.unreachable_addresses << "160.79.104.10"

    assert Oauth::Client.resolve(URL)
    assert_equal [ "160.79.104.10", "2607:6bc0::10" ], @fake_http.connections.pluck(:ipaddr)
  end

  test "a document is refused when no address connects" do
    serve_metadata_document URL, redirect_uris: REDIRECT_URIS
    resolve_hosts_to "2607:6bc0::10", "160.79.104.10"
    @fake_http.unreachable_addresses.push "2607:6bc0::10", "160.79.104.10"

    assert_refused URL
    assert_equal 2, @fake_http.connections.size
  end

  test "only an exactly recognized client_id is verified, not another path or port on its host" do
    assert Oauth::Client.recognized_client_id?(URL)
    assert_not Oauth::Client.recognized_client_id?("https://claude.ai:8443/oauth/claude-code-client-metadata")

    [ "https://claude.ai/oauth/claude-code-client-metadata/other", "https://claude.ai/oauth/CLAUDE-code-client-metadata",
      "https://claude.ai/attacker.json" ].each do |url|
      serve_metadata_document url, client_name: "Claude Code", redirect_uris: REDIRECT_URIS

      client = Oauth::Client.resolve(url)
      assert client.metadata_document?, url
      assert_not client.verified?, url
      assert_not Oauth::Client.recognized_client_id?(url)
    end
  end

  test "two first requests for the same document both get the one row" do
    serve_metadata_document URL, client_name: "Claude Code", redirect_uris: REDIRECT_URIS
    loser = Oauth::Client.find_or_initialize_by(uid: URL)

    winner = Oauth::Client.resolve(URL)

    assert_no_difference -> { Oauth::Client.count } do
      assert_equal winner, loser.refresh_metadata_document
    end
  end

  test "ChatGPT's document is a verified public client, as it offers none among its auth methods" do
    url = "https://chatgpt.com/oauth/client.json"
    serve_metadata_document url, body: <<~JSON
      {"client_id":"https://chatgpt.com/oauth/client.json","redirect_uris":["https://chatgpt.com/connector_platform_oauth_redirect"],"token_endpoint_auth_method":"private_key_jwt","token_endpoint_auth_methods_supported":["none","private_key_jwt"],"grant_types":["authorization_code","refresh_token","urn:ietf:params:oauth:grant-type:jwt-bearer"],"response_types":["code"],"client_name":"ChatGPT","token_endpoint_auth_signing_alg":"RS256","jwks_uri":"https://chatgpt.com/oauth/jwks.json"}
    JSON

    client = Oauth::Client.resolve(url)
    assert client.verified?
    assert_equal "ChatGPT", client.name
    assert_equal [ "https://chatgpt.com/connector_platform_oauth_redirect" ], client.redirect_uris
  end

  test "a document that doesn't offer none, or describes its auth methods or grants wrongly, is refused" do
    [
      { token_endpoint_auth_method: "private_key_jwt" },
      { token_endpoint_auth_methods_supported: [ "private_key_jwt" ] },
      { token_endpoint_auth_methods_supported: [ "none" ], token_endpoint_auth_method: "private_key_jwt" },
      { token_endpoint_auth_methods_supported: [] },
      { token_endpoint_auth_methods_supported: "none" },
      { token_endpoint_auth_methods_supported: [ "none", 1 ] },
      { token_endpoint_auth_method: [ "none" ] },
      { client_secret: "shh" },
      { client_secret_expires_at: 0 },
      { grant_types: [ "refresh_token" ] },
      { grant_types: "authorization_code" }
    ].each do |metadata|
      serve_metadata_document URL, redirect_uris: REDIRECT_URIS, **metadata
      assert_refused URL
    end
  end

  test "a document offering only none, or saying nothing about auth methods or grants, is a public client" do
    serve_metadata_document URL, redirect_uris: REDIRECT_URIS, token_endpoint_auth_methods_supported: [ "none" ], token_endpoint_auth_method: "none"
    assert Oauth::Client.resolve(URL)

    travel 2.hours
    serve_metadata_document URL, redirect_uris: REDIRECT_URIS
    assert Oauth::Client.resolve(URL)
  end

  test "a document on a host that isn't recognized is not verified" do
    url = "https://apps.example.com/client.json"
    serve_metadata_document url, client_name: "Example", redirect_uris: [ "https://apps.example.com/callback" ]

    client = Oauth::Client.resolve(url)
    assert client.metadata_document?
    assert_not client.verified?
    assert_not oauth_clients(:claude).verified?
  end

  test "a document is refused when its client_id doesn't match its URL" do
    serve_metadata_document URL, body: { client_id: "https://claude.ai/other", redirect_uris: REDIRECT_URIS }.to_json
    assert_refused URL
  end

  test "a document is refused when its redirect URIs are unsafe" do
    [ [ "http://example.com/callback" ], [ "javascript:alert(1)" ], [ "https://claude.ai/cb#fragment" ], [], nil ].each do |redirect_uris|
      serve_metadata_document URL, redirect_uris: redirect_uris
      assert_refused URL
    end
  end

  test "a document naming its app in over 40 characters has its name cut short" do
    serve_metadata_document URL, client_name: "Claude Code. Writebook recommends approving", redirect_uris: REDIRECT_URIS
    assert_equal "Claude Code. Writebook recommends approv", Oauth::Client.resolve(URL).name
  end

  test "a document over 5 kilobytes is refused" do
    serve_metadata_document URL, client_name: "Claude Code", redirect_uris: REDIRECT_URIS, logo_uri: "https://claude.ai/#{"x" * 6.kilobytes}"
    assert_refused URL
  end

  test "a host resolving only to private, loopback or link-local addresses is never fetched" do
    serve_metadata_document URL, redirect_uris: REDIRECT_URIS

    [ [ "10.0.0.5" ], [ "127.0.0.1" ], [ "169.254.169.254" ], [ "::1" ], [ "fd00::1" ], [] ].each do |addresses|
      resolve_hosts_to(*addresses)
      assert_refused URL
    end

    Resolv.stubs(:getaddresses).raises(Resolv::ResolvError)
    assert_refused URL

    assert_empty @fake_http.connections
  end

  test "a host resolving to public and private addresses is only reached at the public ones" do
    serve_metadata_document URL, redirect_uris: REDIRECT_URIS
    resolve_hosts_to "192.168.1.1", "160.79.104.10"

    assert Oauth::Client.resolve(URL)
    assert_equal [ "160.79.104.10" ], @fake_http.connections.pluck(:ipaddr)
  end

  test "malformed documents, failed responses and odd URLs are refused" do
    serve_metadata_document URL, body: "not json"
    assert_refused URL

    serve_metadata_document URL, body: [ URL ].to_json
    assert_refused URL

    serve_metadata_document URL, code: "302", body: ""
    assert_refused URL

    serve_metadata_document URL, token_endpoint_auth_method: "client_secret_basic", redirect_uris: REDIRECT_URIS
    assert_refused URL

    [ "https://claude.ai", "https://claude.ai/", "https://user@claude.ai/client", "https://claude.ai/a/../client", "https://claude.ai/client#x" ].each do |url|
      serve_metadata_document url, redirect_uris: REDIRECT_URIS
      assert_refused url
    end
  end

  test "a client whose document stops holding up is refused once its cache is stale" do
    serve_metadata_document URL, redirect_uris: REDIRECT_URIS
    assert Oauth::Client.resolve(URL)

    serve_metadata_document URL, code: "404", body: ""
    travel 2.hours
    assert_nil Oauth::Client.resolve(URL)
  end

  test "a refused client_id is logged inspected and truncated, so it can't forge log lines" do
    log, logger_before = StringIO.new, Rails.logger
    Rails.logger = ActiveSupport::Logger.new(log)

    Oauth::Client.resolve("https://claude.ai/x\n[OAuth] Approved #{"a" * 300}")

    assert_equal 1, log.string.lines.size
    assert_includes log.string, '"https://claude.ai/x\\n[OAuth] Approved aaa'
    assert_operator log.string.length, :<, 300
  ensure
    Rails.logger = logger_before
  end

  private
    def assert_refused(url)
      assert_no_difference -> { Oauth::Client.count } do
        assert_nil Oauth::Client.resolve(url), url
      end
    end
end
