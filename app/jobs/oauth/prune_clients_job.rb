class Oauth::PruneClientsJob < ApplicationJob
  def perform
    Oauth::Client.prune_unused
  end
end
