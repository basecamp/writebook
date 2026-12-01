class Accounts::OutsideAppsController < ApplicationController
  before_action :ensure_can_administer, :ensure_signed_in_with_a_session

  def index
    @clients = Oauth::Client.ever_connected.or(Oauth::Client.trusted).or(Oauth::Client.metadata_documents).order(created_at: :desc)
    @connected_user_counts = @clients.connected_user_counts
  end
end
