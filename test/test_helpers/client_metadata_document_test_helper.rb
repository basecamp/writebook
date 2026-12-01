# Serves Client ID Metadata Documents from memory, so no test reaches the network.
# DNS answers come from a stub of Resolv.getaddresses, which Surfguard resolves
# through.
module ClientMetadataDocumentTestHelper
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
      @fake_http = FakeHttp.new
      Oauth::ClientMetadataDocument.http = @fake_http
      resolve_hosts_to "160.79.104.10"
    end

    base.teardown do
      Oauth::ClientMetadataDocument.http = Net::HTTP
    end
  end

  def resolve_hosts_to(*addresses)
    Resolv.stubs(:getaddresses).returns(addresses)
  end

  def serve_metadata_document(url, code: "200", body: nil, **metadata)
    @fake_http.documents[url] = [ code, body || { client_id: url, **metadata }.to_json ]
  end
end
