class AddLastUsedAtToOauthRefreshTokens < ActiveRecord::Migration[8.0]
  def change
    add_column :oauth_refresh_tokens, :last_used_at, :datetime
  end
end
