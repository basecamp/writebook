class Account < ApplicationRecord
  include Joinable

  # The iframe embed allowlist for this install, as EmbedProvider config entries.
  # Nil leaves embeds permissive; FirstRun seeds the curated defaults for new
  # installs, and an install upgraded from before the column keeps nil.
  serialize :embed_providers, coder: JSON

  # Which outside apps (OAuth clients other than the Writebook CLI) people may
  # connect: none, only verified ones (Oauth::Client#verified?), or any.
  enum :outside_apps, %w[ off verified any ].index_by(&:itself), prefix: true, validate: true

  def allows_outside_app?(client)
    if outside_apps_any?
      true
    elsif outside_apps_verified?
      client.verified?
    else
      false
    end
  end
end
