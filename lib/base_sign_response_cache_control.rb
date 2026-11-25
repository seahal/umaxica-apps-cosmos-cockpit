# frozen_string_literal: true

# Apply even when the request is rejected before its controller runs.
class BaseSignResponseCacheControl
  SIGN_PATH = %r{\A/(?:sign(?:/interruption)?|oidc/callback)(?:\.[^/]+)?/?\z}
  REGISTRATION_PATH = %r{\A/ceremony_bindings/[^/]+/confirmation(?:\.[^/]+)?/?\z}

  public

  def initialize(app, hosts:, environment: ENV)
    @app = app
    @app_hosts = host_names(hosts.base_service.host, environment["PUBLIC_BASE_SERVICE_URL"], "base.app.localhost")
    @org_hosts = host_names(hosts.base_staff.host, environment["PUBLIC_BASE_STAFF_URL"], "base.org.localhost")
    @exit_hosts = (
      host_names(hosts.exit_service.host, environment["PRIVATE_EXIT_SERVICE_URL"], "exit.app.localhost") +
      host_names(hosts.exit_staff.host, environment["PRIVATE_EXIT_STAFF_URL"], "exit.org.localhost")
    ).freeze
  end

  def call(env)
    path = ActionDispatch::Journey::Router::Utils.normalize_path(env.fetch("PATH_INFO"))
    status, headers, body = @app.call(env)
    host = ActionDispatch::Request.new(env).host.downcase
    exit_host = @exit_hosts.include?(host)
    return [status, headers, body] unless exit_host || sign_path?(host, path)

    filtered = headers.dup
    filtered.delete_if { |name, _| name.casecmp("cache-control").zero? }
    filtered["cache-control"] = "no-store"
    if exit_host
      filtered.delete_if { |name, _| name.casecmp("referrer-policy").zero? }
      filtered["referrer-policy"] = "no-referrer"
    end
    [status, filtered, body]
  end

  private

  def host_names(origin_host, public_host, local_host)
    names = [origin_host, public_host, local_host].compact
    names.map!(&:downcase)
    names.freeze
  end

  def sign_path?(host, path)
    if @app_hosts.include?(host)
      SIGN_PATH.match?(path) || REGISTRATION_PATH.match?(path)
    else
      @org_hosts.include?(host) && SIGN_PATH.match?(path)
    end
  end
end
