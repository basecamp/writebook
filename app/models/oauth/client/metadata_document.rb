# A client whose client_id is the https URL of its Client ID Metadata Document
# (Oauth::ClientMetadataDocument). Its row caches the document until
# metadata_expires_at, and the consent page fetches it again once that's past.
#
# A client_id listed in RECOGNIZED_CLIENT_IDS marks the app as verified: it
# matches exactly, so another path, port or spelling on the same host doesn't.
# Verified apps still ask for consent every time.
#
# A document that can't be fetched or doesn't hold up isn't fetched again for
# FAILURE_TTL, so a failing URL can't be used to make Writebook fetch it on
# every request.
module Oauth::Client::MetadataDocument
  extend ActiveSupport::Concern

  # The client_id URLs vendors publish for their apps. Add the hosted Claude
  # apps' and Cursor's once they publish theirs.
  RECOGNIZED_CLIENT_IDS = {
    "Claude Code" => "https://claude.ai/oauth/claude-code-client-metadata",
    "ChatGPT" => "https://chatgpt.com/oauth/client.json"
  }.freeze
  CACHE_TTL = 1.hour
  FAILURE_TTL = 5.minutes

  class_methods do
    def resolve(client_id)
      if Oauth::ClientMetadataDocument.url?(client_id)
        client = find_or_initialize_by(uid: client_id)

        if client.metadata_fresh?
          client
        else
          client.refresh_metadata_document
        end
      else
        find_by_client_id(client_id)
      end
    end

    def recognized_client_id?(client_id)
      RECOGNIZED_CLIENT_IDS.value?(client_id)
    end
  end

  def metadata_document?
    metadata_expires_at.present?
  end

  def metadata_fresh?
    metadata_document? && metadata_expires_at.future?
  end

  def recognized?
    metadata_document? && self.class.recognized_client_id?(uid)
  end

  def metadata_document_host
    URI.parse(uid).host
  end

  # Returns nil when the document can't be fetched or doesn't hold up, so the
  # app is refused rather than served from a copy Writebook couldn't confirm.
  # When two first requests for one URL race to create its row, the loser uses
  # the winner's.
  def refresh_metadata_document
    unless Rails.cache.exist?(failure_cache_key)
      update! **Oauth::ClientMetadataDocument.new(uid).fetch, metadata_expires_at: CACHE_TTL.from_now
      self
    end
  rescue ActiveRecord::RecordNotUnique
    self.class.find_by!(uid: uid)
  rescue Oauth::ClientMetadataDocument::Invalid, ActiveRecord::RecordInvalid => error
    Rails.logger.info "[OAuth] Refused the metadata document at #{uid.truncate(200).inspect}: #{error.message.inspect}"
    Rails.cache.write failure_cache_key, true, expires_in: FAILURE_TTL
    nil
  end

  private
    def failure_cache_key
      "oauth/client_metadata_document/failed/#{Digest::SHA256.hexdigest(uid)}"
    end
end
