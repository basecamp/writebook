require "test_helper"

class Oauth::ClientTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "registering schedules pruning of unused clients" do
    assert_enqueued_with job: Oauth::PruneClientsJob do
      Oauth::Client.register(client_name: "Claude", redirect_uris: [ "https://claude.ai/api/mcp/auth_callback" ])
    end
  end

  test "creating an authorization code schedules pruning" do
    client = oauth_clients(:claude)

    assert_enqueued_with job: Oauth::PruneClientsJob do
      Oauth::AuthorizationCode.generate!(client: client, user: users(:david), redirect_uri: client.redirect_uris.first,
        code_challenge: Oauth::Pkce.challenge_for("v" * 43), scope: Oauth::Scoped::READ)
    end
  end

  test "seeding trusts the well-known apps once, and leaves an app the administrator stopped trusting alone" do
    oauth_clients(:claude_code).destroy!
    oauth_clients(:chatgpt).distrust

    Rails.application.load_seed

    assert Oauth::Client.find_by!(uid: "https://claude.ai/oauth/claude-code-client-metadata").verified?
    assert_not oauth_clients(:chatgpt).reload.verified?
  end

  test "pruning deletes clients older than 30 days that never got a token and aren't trusted, with their codes" do
    unused, unnamed = oauth_clients(:cursor), oauth_clients(:unnamed)
    Oauth::AuthorizationCode.generate!(client: unused, user: users(:david), redirect_uri: unused.redirect_uris.first,
      code_challenge: Oauth::Pkce.challenge_for("v" * 43), scope: Oauth::Scoped::READ)

    travel 31.days do
      recent = Oauth::Client.register(client_name: "Recent", redirect_uris: [ "https://example.com/callback" ])

      assert_difference -> { Oauth::Client.count } => -2, -> { Oauth::AuthorizationCode.count } => -1 do
        Oauth::PruneClientsJob.perform_now
      end

      assert Oauth::Client.exists?(oauth_clients(:claude).id)
      assert Oauth::Client.exists?(oauth_clients(:chatgpt).id)
      assert Oauth::Client.exists?(recent.id)
      assert_not Oauth::Client.exists?(unused.id)
      assert_not Oauth::Client.exists?(unnamed.id)
    end
  end

  test "pruning deletes access tokens a day past expiry, and the refresh token keeps when one was last used" do
    refresh_token = oauth_refresh_tokens(:davids_claude)
    old, recent = 2.times.map { refresh_token.issue_access_token! }

    travel 1.hour + 1.day + 1.minute
    recent.update!(expires_at: 1.hour.ago)
    old.record_use

    Oauth::PruneClientsJob.perform_now

    assert_not Oauth::AccessToken.exists?(old.id)
    assert Oauth::AccessToken.exists?(recent.id)
    assert_equal Time.current.to_i, refresh_token.reload.last_used_at.to_i
  end

  test "pruning deletes codes more than a day past expiry, redeemed or not, for clients that stay connected" do
    client = oauth_clients(:claude)
    redeemed, unredeemed, recent = 3.times.map do
      Oauth::AuthorizationCode.generate!(client: client, user: users(:david), redirect_uri: client.redirect_uris.first,
        code_challenge: Oauth::Pkce.challenge_for("v" * 43), scope: Oauth::Scoped::READ)
    end
    redeemed.redeem!(client: client, redirect_uri: client.redirect_uris.first, code_verifier: "v" * 43)

    travel 2.days
    recent.update!(expires_at: 1.hour.ago)

    Oauth::PruneClientsJob.perform_now

    assert Oauth::Client.exists?(client.id)
    assert_not Oauth::AuthorizationCode.exists?(redeemed.id)
    assert_not Oauth::AuthorizationCode.exists?(unredeemed.id)
    assert Oauth::AuthorizationCode.exists?(recent.id)
  end
end
