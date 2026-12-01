class Accounts::OutsideApps::TrustsController < ApplicationController
  before_action :ensure_can_administer, :ensure_signed_in_with_a_session
  before_action :set_client

  def create
    @client.trust
    redirect_to account_outside_apps_url
  end

  def destroy
    @client.distrust
    @client.disconnect_everyone unless Current.account.allows_outside_app?(@client)
    redirect_to account_outside_apps_url
  end

  private
    def set_client
      @client = Oauth::Client.find(params[:outside_app_id])
    end
end
