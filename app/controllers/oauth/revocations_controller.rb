# RFC 7009: revoke a token the client no longer needs. Revoking a refresh
# token revokes its whole family. An API token is deleted, so the CLI can
# revoke one it signed in with the same way. A client only revokes tokens
# issued to it, and API tokens belong to the CLI. Always answers 200 — whether
# the token existed is not the caller's business.
class Oauth::RevocationsController < Oauth::BaseController
  before_action :require_recognized_client

  def create
    if refresh_token = Oauth::RefreshToken.find_by_raw_token(params[:token])
      refresh_token.revoke_family if refresh_token.issued_to?(@client)
    elsif access_token = Oauth::AccessToken.find_by_raw_token(params[:token])
      access_token.revoke if access_token.issued_to?(@client)
    elsif api_token = ApiToken.find_by_raw_token(params[:token])
      api_token.destroy if @client.nil?
    end

    head :ok
  end
end
