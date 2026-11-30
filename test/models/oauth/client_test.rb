require "test_helper"

class Oauth::ClientTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "registering schedules pruning of unused clients" do
    assert_enqueued_with job: Oauth::PruneClientsJob do
      Oauth::Client.register(client_name: "Claude", redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ])
    end
  end

  test "pruning deletes clients older than 30 days that never got a token, with their codes" do
    unused, unnamed = oauth_clients(:cursor), oauth_clients(:unnamed)
    Oauth::AuthorizationCode.generate!(client: unused, user: users(:david), redirect_uri: unused.redirect_uris.first,
      code_challenge: Oauth::Pkce.challenge_for("v" * 43), scope: Oauth::Scoped::READ)

    travel 31.days do
      recent = Oauth::Client.register(client_name: "Recent", redirect_uris: [ "https://example.com/callback" ])

      assert_difference -> { Oauth::Client.count } => -2, -> { Oauth::AuthorizationCode.count } => -1 do
        Oauth::PruneClientsJob.perform_now
      end

      assert Oauth::Client.exists?(oauth_clients(:claude).id)
      assert Oauth::Client.exists?(recent.id)
      assert_not Oauth::Client.exists?(unused.id)
      assert_not Oauth::Client.exists?(unnamed.id)
    end
  end
end
