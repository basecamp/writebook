class AddOutsideAppsToAccounts < ActiveRecord::Migration[8.0]
  def change
    add_column :accounts, :outside_apps, :string, default: "any", null: false
  end
end
