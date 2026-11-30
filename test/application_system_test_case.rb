require "test_helper"

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  include SystemTestHelper

  driven_by :selenium, using: :headless_chrome, screen_size: [ 1400, 1400 ]
end

# Chrome 158 rejects the "*" origin that Capybara 3.40 clears browser data
# with when it resets a session (teamcapybara/capybara#2865). Until Capybara
# ships a fix, clear the cookies and the app's local storage instead.
module ChromeResetWithoutWildcardOrigin
  def reset!
    super
  rescue Selenium::WebDriver::Error::InvalidArgumentError
    execute_cdp("Network.clearBrowserCookies")

    if server = Capybara.current_session.server
      execute_cdp("Storage.clearDataForOrigin", origin: server.base_url, storageTypes: "local_storage")
    end
  end
end

Capybara::Selenium::Driver::ChromeDriver.prepend ChromeResetWithoutWildcardOrigin
