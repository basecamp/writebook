# A client whose client_id is the https URL of its Client ID Metadata Document
# (Oauth::ClientMetadataDocument). Its row caches the document until
# metadata_expires_at, and the consent page fetches it again once that's past.
#
# A document on one of RECOGNIZED_HOSTS marks the app as verified: the host is
# the one fact about the app that Writebook checked itself. Verified apps still
# ask for consent every time.
module Oauth::Client::MetadataDocument
  extend ActiveSupport::Concern

  RECOGNIZED_HOSTS = %w[ claude.ai chatgpt.com cursor.com ].freeze
  CACHE_TTL = 1.hour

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
  end

  def metadata_document?
    metadata_expires_at.present?
  end

  def metadata_fresh?
    metadata_document? && metadata_expires_at.future?
  end

  def verified?
    metadata_document? && metadata_document_host.in?(RECOGNIZED_HOSTS)
  end

  def metadata_document_host
    URI.parse(uid).host
  end

  # Returns nil when the document can't be fetched or doesn't hold up, so the
  # app is refused rather than served from a copy Writebook couldn't confirm.
  def refresh_metadata_document
    update! **Oauth::ClientMetadataDocument.new(uid).fetch, metadata_expires_at: CACHE_TTL.from_now
    self
  rescue Oauth::ClientMetadataDocument::Invalid, ActiveRecord::RecordInvalid => error
    Rails.logger.info "[OAuth] Refused the metadata document at #{uid}: #{error.message}"
    nil
  end
end
