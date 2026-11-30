class Accounts::OutsideApps::ConnectionsController < ApplicationController
  before_action :ensure_can_administer, :ensure_signed_in_with_a_session

  def destroy
    Oauth::Client.find(params[:outside_app_id]).disconnect_everyone
    redirect_to account_outside_apps_url
  end
end
