class CreateOauthClientsAndAuthorizationCodes < ActiveRecord::Migration[8.0]
  def change
    create_table :oauth_clients do |t|
      t.string :uid, null: false, index: { unique: true }
      t.string :name
      t.json :redirect_uris, null: false
      t.timestamps
    end

    create_table :oauth_authorization_codes do |t|
      t.string :code_digest, null: false, index: { unique: true }
      t.references :client, null: false
      t.references :user, null: false
      t.references :refresh_token
      t.string :redirect_uri, null: false
      t.string :code_challenge, null: false
      t.string :scope, default: "read write", null: false
      t.datetime :expires_at, null: false
      t.datetime :redeemed_at
      t.timestamps
    end

    add_reference :oauth_refresh_tokens, :client
  end
end
