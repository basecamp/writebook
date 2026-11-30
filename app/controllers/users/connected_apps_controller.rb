class Users::ConnectedAppsController < ApplicationController
  include UserScoped

  before_action :ensure_current_user, :ensure_signed_in_with_a_session

  def destroy
    Oauth::Client.connected_by(@user).find(params[:id]).disconnect(@user)
    redirect_to edit_user_profile_url(@user)
  end
end
