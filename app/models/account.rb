class Account < ApplicationRecord
  include Joinable

  # The iframe embed allowlist for this install, as EmbedProvider config entries.
  # Nil leaves embeds permissive; FirstRun seeds the curated defaults for new
  # installs, and an install upgraded from before the column keeps nil.
  serialize :embed_providers, coder: JSON

  # Which outside apps (OAuth clients other than the Writebook CLI) people may
  # connect: none, only verified ones (Oauth::Client#verified?), or any.
  enum :outside_apps, %w[ off verified any ].index_by(&:itself), prefix: true, validate: true

  # For a client_id before it's looked up, so a verified-only account never
  # fetches a document from a host it doesn't recognize.
  def allows_outside_app_client_id?(client_id)
    if outside_apps_any?
      true
    elsif outside_apps_verified?
      Oauth::Client.recognized_client_id?(client_id)
    else
      false
    end
  end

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
