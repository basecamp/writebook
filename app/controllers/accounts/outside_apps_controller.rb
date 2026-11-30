class Accounts::OutsideAppsController < ApplicationController
  before_action :ensure_can_administer, :ensure_signed_in_with_a_session

  def index
    @clients = Oauth::Client.order(created_at: :desc)
  end
end
