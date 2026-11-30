module VersionHelper
  def version_badge
    tag.span(Rails.application.config.app_version, class: "badge")
  end
end
