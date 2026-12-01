class AddAudienceToOauthTables < ActiveRecord::Migration[8.0]
  def change
    add_column :oauth_authorization_codes, :audience, :string
    add_column :oauth_refresh_tokens, :audience, :string
    add_column :oauth_access_tokens, :audience, :string
  end
end
