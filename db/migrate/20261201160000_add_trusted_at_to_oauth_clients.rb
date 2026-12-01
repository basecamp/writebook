class AddTrustedAtToOauthClients < ActiveRecord::Migration[8.0]
  def change
    add_column :oauth_clients, :trusted_at, :datetime
  end
end
