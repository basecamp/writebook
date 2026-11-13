source "https://rubygems.org"

ruby file: ".ruby-version"

gem "rails", github: "rails/rails"

# Drivers
gem "sqlite3", "~> 2.9"
gem "redis", ">= 4.0.1"
gem "redis-client", ">= 0.28.0"

# Deployment
gem "puma", "~> 7.2", ">= 7.2.2"

# Jobs
gem "resque", "~> 3.2.0"
gem "resque-pool", "~> 0.8.0"

# Front-end
gem "propshaft"
gem "importmap-rails"
gem "turbo-rails"
gem "stimulus-rails"

# Other
gem "jbuilder"
gem "redcarpet", "~> 3.6"
gem "rouge", "~> 4.5"
gem "bcrypt", "~> 3.1.7"
gem "image_processing", "~> 1.13"
gem "rqrcode"
gem "surfguard", "~> 0.2.0"
gem "thruster"
gem "useragent", github: "basecamp/useragent"
gem "front_matter_parser"

group :development, :test do
  gem "debug"
  gem "faker", require: false
  gem "brakeman", require: false
  gem "rubocop-rails-omakase", require: false
end

group :development do
  gem "web-console"
end

group :test do
  gem "capybara"
  gem "mocha"
  gem "rails-jsdom", github: "jakehow/rails-jsdom", branch: "load-app-entry"
  gem "selenium-webdriver"
end
