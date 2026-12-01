class Accounts::OutsideAppPoliciesController < ApplicationController
  before_action :ensure_can_administer, :ensure_signed_in_with_a_session

  def update
    Current.account.update!(params.expect(account: [ :outside_apps ]))
    redirect_to account_outside_apps_url
  end
end
