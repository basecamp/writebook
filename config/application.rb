require_relative "boot"

require "rails/all"

# Require the gems listed in Gemfile, including any gems
# you've limited to :test, :development, or :production.
Bundler.require(*Rails.groups)

module Writebook
  class Application < Rails::Application
    # Initialize configuration defaults for originally generated Rails version.
    config.load_defaults 7.2

    # Please, add to the `ignore` list any other `lib` subdirectories that do
    # not contain `.rb` files, or that should not be reloaded or eager loaded.
    # Common ones are `templates`, `generators`, or `middleware`, for example.
    config.autoload_lib(ignore: %w[rails_ext assets tasks])

    # Configuration for the application, engines, and railties goes here.
    #
    # These settings can be overridden in specific environments using the files
    # in config/environments, which are processed later.
    #
    # config.time_zone = "Central Time (US & Canada)"
    # config.eager_load_paths << Rails.root.join("extras")

    # Opt in to 8.0 timezone behavior
    config.active_support.to_time_preserves_timezone = :zone

    # The self-hosted MCP server (writebook mcp serve): its exact resource URL,
    # and the secret it exchanges tokens with (Oauth::McpServer).
    config.x.mcp_server.url = ENV["MCP_SERVER_URL"].presence
    config.x.mcp_server.secret = ENV["MCP_SERVER_SECRET"].presence
  end
end
