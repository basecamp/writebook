require "test_helper"

class Oauth::MetadataControllerTest < ActionDispatch::IntegrationTest
  test "show describes the authorization server" do
    get oauth_metadata_url
    assert_response :success

    metadata = response.parsed_body
    assert_equal "http://www.example.com", metadata["issuer"]
    assert_equal new_oauth_authorization_url, metadata["authorization_endpoint"]
    assert_equal oauth_tokens_url, metadata["token_endpoint"]
    assert_equal oauth_clients_url, metadata["registration_endpoint"]
    assert_equal oauth_revocations_url, metadata["revocation_endpoint"]
    assert_equal oauth_device_authorizations_url, metadata["device_authorization_endpoint"]
    assert_equal [ "code" ], metadata["response_types_supported"]
    assert_equal [ "authorization_code", "urn:ietf:params:oauth:grant-type:device_code", "refresh_token" ], metadata["grant_types_supported"]
    assert_equal [ "S256" ], metadata["code_challenge_methods_supported"]
    assert_equal [ "none" ], metadata["token_endpoint_auth_methods_supported"]
    assert_equal [ "read", "write", "admin" ], metadata["scopes_supported"]
    assert metadata["client_id_metadata_document_supported"]
  end

  test "show is at the well-known path" do
    assert_equal "/.well-known/oauth-authorization-server", oauth_metadata_path
  end
end
