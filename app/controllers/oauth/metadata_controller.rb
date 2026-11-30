# RFC 8414 authorization server metadata, so a client that only knows this
# Writebook's address can find its OAuth endpoints and register itself.
class Oauth::MetadataController < Oauth::BaseController
  def show
    render json: {
      issuer: root_url.chomp("/"),
      authorization_endpoint: new_oauth_authorization_url,
      token_endpoint: oauth_tokens_url,
      registration_endpoint: (oauth_clients_url if Current.account.outside_apps_any?),
      revocation_endpoint: oauth_revocations_url,
      device_authorization_endpoint: oauth_device_authorizations_url,
      response_types_supported: %w[ code ],
      response_modes_supported: %w[ query ],
      grant_types_supported: Oauth::GRANT_TYPES,
      code_challenge_methods_supported: %w[ S256 ],
      token_endpoint_auth_methods_supported: %w[ none ],
      revocation_endpoint_auth_methods_supported: %w[ none ],
      scopes_supported: %w[ read write admin ],
      client_id_metadata_document_supported: !Current.account.outside_apps_off?
    }.compact
  end
end
