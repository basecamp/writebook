class AddMetadataExpiresAtToOauthClients < ActiveRecord::Migration[8.0]
  def change
    add_column :oauth_clients, :metadata_expires_at, :datetime
  end
end
