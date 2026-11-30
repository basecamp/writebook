# Serves Client ID Metadata Documents from memory, so no test reaches the network.
module ClientMetadataDocumentTestHelper
  class FakeResolver
    attr_reader :addresses

    def initialize
      @addresses = Hash.new { [ "203.0.113.10" ] }
    end

    def getaddresses(host)
      addresses[host]
    end
  end

  class FakeHttp
    Response = Struct.new(:code, :body) do
      def read_body
        body.scan(/.{1,1024}/m).each { yield it }
      end
    end

    attr_reader :documents, :connections, :unreachable_addresses

    def initialize
      @documents = {}
      @connections = []
      @unreachable_addresses = []
    end

    def start(host, port, proxy, **options)
      connections << { host: host, proxy: proxy, **options }
      raise Errno::ENETUNREACH if options[:ipaddr].in?(unreachable_addresses)

      @host = host
      yield self
    end

    def request_get(path, headers)
      code, body = documents.fetch("https://#{@host}#{path}") { [ "404", "" ] }
      yield Response.new(code, body)
    end
  end

  def self.included(base)
    base.setup do
      @fake_http, @fake_resolver = FakeHttp.new, FakeResolver.new
      Oauth::ClientMetadataDocument.http, Oauth::ClientMetadataDocument.resolver = @fake_http, @fake_resolver
    end

    base.teardown do
      Oauth::ClientMetadataDocument.http, Oauth::ClientMetadataDocument.resolver = Net::HTTP, Resolv
    end
  end

  def serve_metadata_document(url, code: "200", body: nil, **metadata)
    @fake_http.documents[url] = [ code, body || { client_id: url, **metadata }.to_json ]
  end
end
