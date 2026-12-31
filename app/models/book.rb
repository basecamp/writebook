class Book < ApplicationRecord
  include Accessable, Sluggable

  has_many :leaves, dependent: :destroy
  has_one_attached :cover, dependent: :purge_later

  scope :ordered, -> { order(:position_score, :id) }
  scope :published, -> { where(published: true) }

  before_create :position_at_end

  validates :title, presence: true

  enum :theme, %w[ black blue green magenta orange violet white ].index_by(&:itself), suffix: true, default: :blue

  def self.reorder_to_position(ids, position:)
    Current.account.with_lock do
      books = ordered.lock.to_a
      books_by_id = books.index_by { it.id.to_s }
      ids = Array(ids).map(&:to_s)
      raise ActiveRecord::RecordNotFound if ids.empty? || ids.uniq.length != ids.length

      moving = ids.map do |id|
        books_by_id.fetch(id) { raise ActiveRecord::RecordNotFound, "Couldn't find Book with 'id'=#{id}" }
      end
      reordered = books - moving
      reordered.insert(position.clamp(0, reordered.length), *moving)
      reordered.each.with_index(1) { |book, index| book.update!(position_score: index) }
    end
  end

  def press(leafable, leaf_params)
    leaves.create! leaf_params.merge(leafable: leafable)
  end

  def markable
    leaves.active.positioned.map { it.leafable.markable }.join("\n\n")
  end

  def fingerprint
    Digest::SHA256.hexdigest [ title, subtitle, author, theme, cover.attached? ? cover.blob.checksum : nil ].join("\0")
  end

  private
    def position_at_end
      Current.account.with_lock do
        self.position_score = (Book.maximum(:position_score) || 0) + 1
      end
    end
end
