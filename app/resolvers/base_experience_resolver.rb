# typed: false
# frozen_string_literal: true

module BaseExperienceResolver
  OPTIONS = DisplaySnapshotCodec::VALUES.merge("theme" => %w(system light dark)).freeze
  REGIONAL_FIELDS = %w(language date_format time_format currency).freeze

  module_function

  def resolve(values, context = {})
    region = context[:ri] || values.fetch("region", "jp")
    regional =
      if region == "us"
        { language: "en", date_format: "us", time_format: "12", currency: "usd" }
      else
        {}
      end

    Actor::Preference::DEFAULTS.merge(regional).merge(values.symbolize_keys.except(:screen)).merge(
      region: region,
      language: context[:lx] || values["language"] || regional.fetch(:language, "ja"),
    ).merge(
      { timezone: context[:tz],
        theme: context[:ct],
        currency: context[:cu],
        date_format: context[:df],
        time_format: context[:tf],
        motion: context[:mo],
        density: context[:dn],
        page_size: context[:ps], }.compact,
    )
  end

  def update(values, field, value)
    values = values.except(*REGIONAL_FIELDS) if field == "region" && values.fetch("region", "jp") != value
    values.merge(field => value)
  end
end
