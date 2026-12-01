# What a grant and the tokens minted from it may do: "read" for a read-only
# token, which reads the books its user can read and nothing more; "read write"
# to also change books; and "read write admin" to also manage people and
# account settings. Tokens inherit their scope and never widen it.
module Oauth::Scoped
  extend ActiveSupport::Concern

  READ = "read"
  FULL = "read write"
  ADMIN = "read write admin"

  included do
    validates :scope, inclusion: { in: [ READ, FULL, ADMIN ] }
  end

  class_methods do
    # RFC 6749 §3.3: values separated by single spaces, so a tab or a doubled
    # space is malformed rather than read as a separator. Asking for nothing
    # means full access, without admin. Admin includes write: managing people
    # is more than changing books.
    def normalize_scope(requested)
      values = requested.to_s.split(/ /, -1)

      if (values - %w[ read write admin ]).any?
        raise Oauth::Error.invalid_scope
      elsif values.include?("admin")
        ADMIN
      elsif values.include?("write") || values.empty?
        FULL
      else
        READ
      end
    end

    def without_admin(scope)
      if scope == ADMIN
        FULL
      else
        scope
      end
    end

    # Admin is only granted to someone who can administer, and only when they
    # agree to it. Anyone else gets the rest of what was asked for.
    def grantable_scope(scope, user:, admin_confirmed:)
      if scope == ADMIN && !(user.can_administer? && admin_confirmed)
        FULL
      else
        scope
      end
    end
  end

  def read_only?
    scope == READ
  end

  def admin?
    scope == ADMIN
  end

  def scope_without_admin
    self.class.without_admin(scope)
  end
end
