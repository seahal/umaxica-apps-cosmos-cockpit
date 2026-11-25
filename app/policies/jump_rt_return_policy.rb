# typed: false
# frozen_string_literal: true

module JumpRtReturnPolicy
  module_function

  # The Rails-side Jump contract is a reviewable data table. `issuer_namespace` is the signing
  # identity, `destination_namespace` is the origin named by the signed URL, and `purpose` explains
  # why the edge exists. Origins are resolved only through JumpRtSurface; host spelling never
  # changes the graph.
  EDGE_CATALOG = [].freeze

  # Frozen directed graph derived from the table above. Keep this projection because the runtime
  # verifier needs only the pair, while the catalog remains available to audits and handoffs.
  ALLOWED_EDGES = EDGE_CATALOG.map do |edge|
    [edge.fetch(:issuer_namespace), edge.fetch(:destination_namespace)].freeze
  end.freeze

  APP_REGISTRATION_PATH = %r{\A/ceremony_bindings/[A-Za-z0-9_-]{22}/confirmation\z}

  def allowed_source?(destination_origin:, source:, request_path: nil)
    if APP_REGISTRATION_PATH.match?(request_path.to_s)
      return normalize_origin(destination_origin) == ClientRegistrationPeerValue.base_origin &&
          normalize_origin(source) == ClientRegistrationPeerValue.auth_origin
    end

    if request_path == "/sign/out/completion"
      destination = normalize_origin(destination_origin)
      hosts = Rails.configuration.x.boot_config.fetch(:hosts)
      expected_source =
        case destination
        when JumpRtSurface.issuer_origin("BASE_APP") then hosts.visa_service.to_s
        when JumpRtSurface.issuer_origin("BASE_ORG") then hosts.visa_staff.to_s
        end
      return expected_source.present? && normalize_origin(source) == expected_source
    end

    destination = namespace_for_origin(normalize_origin(destination_origin))
    source_namespace = namespace_for_origin(normalize_origin(source))
    return false if destination.nil? || source_namespace.nil?

    ALLOWED_EDGES.include?([source_namespace, destination])
  end

  # Configured origins must be pairwise distinct; an ambiguous identity is a configuration error,
  # not a reason to pick one namespace.
  def namespace_for_origin(origin)
    return nil if origin.nil?

    matches = JumpRtSurface::ISSUER_NAMESPACES.select { |namespace| JumpRtSurface.issuer_origin(namespace) == origin }
    raise JumpRtConfigurationError,
          "Jump issuer origin #{origin} is configured for #{matches.join(", ")}" if matches.size > 1

    matches.first
  end

  def normalize_origin(value)
    uri = URI.parse(value.to_s)
    return nil unless uri.is_a?(URI::HTTP)
    return nil unless %w(http https).include?(uri.scheme)
    return nil if uri.host.blank?
    return nil if uri.userinfo.present?
    return nil unless uri.path.empty? && uri.query.nil? && uri.fragment.nil?

    port = (uri.port && uri.port != default_port_for(uri.scheme)) ? ":#{uri.port}" : ""
    "#{uri.scheme.downcase}://#{uri.host.downcase}#{port}"
  rescue URI::InvalidURIError
    nil
  end

  def default_port_for(scheme)
    scheme.to_s.casecmp("https").zero? ? 443 : 80
  end
end
