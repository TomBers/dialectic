import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/dialectic start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if config_env() != :test and System.get_env("PHX_SERVER") do
  config :dialectic, DialecticWeb.Endpoint, server: true
end

config :dialectic,
       :mcp_gateway_enabled,
       config_env() == :prod and System.get_env("PHX_SERVER") not in [nil, ""]

mcp_resource = System.get_env("MCP_PUBLIC_URL") || "http://127.0.0.1:4001/mcp"

if config_env() != :prod or System.get_env("MCP_PUBLIC_URL") do
  if config_env() == :prod and not String.starts_with?(mcp_resource, "https://") do
    raise "MCP_PUBLIC_URL must use HTTPS in production"
  end

  config :dialectic, :mcp_resource, mcp_resource

  mcp_redirects =
    case System.get_env("MCP_REDIRECT_URIS") do
      nil ->
        if config_env() == :prod,
          do: [],
          else: [
            "http://localhost:6274/oauth/callback",
            "http://localhost:6274/oauth/callback/debug"
          ]

      value ->
        String.split(value, ",", trim: true) |> Enum.map(&String.trim/1)
    end

  config :dialectic, :mcp_oauth_clients, %{
    "rationalgrid-mcp" => %{name: "RationalGrid for ChatGPT", redirect_uris: mcp_redirects}
  }
end

tigris_access_key_id = System.get_env("AWS_ACCESS_KEY_ID")
tigris_secret_access_key = System.get_env("AWS_SECRET_ACCESS_KEY")
tigris_endpoint_url = System.get_env("AWS_ENDPOINT_URL_S3")
tigris_bucket = System.get_env("BUCKET_NAME") || System.get_env("TIGRIS_BUCKET")

if tigris_access_key_id && tigris_secret_access_key && tigris_endpoint_url && tigris_bucket do
  config :dialectic, :profile_image_storage,
    tigris: [
      access_key_id: tigris_access_key_id,
      secret_access_key: tigris_secret_access_key,
      region: System.get_env("AWS_REGION") || "auto",
      endpoint_url: tigris_endpoint_url,
      bucket: tigris_bucket,
      public_base_url: System.get_env("TIGRIS_PUBLIC_BASE_URL")
    ]
end

if config_env() == :prod do
  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :dialectic, Dialectic.Repo,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    queue_target: 5000,
    queue_interval: 1000,
    timeout: 15_000,
    connect_timeout: 15_000,
    handshake_timeout: 15_000,
    ownership_timeout: 60_000,
    socket_options: maybe_ipv6,
    # Prevent idle connection drops on Fly.io
    after_connect: {Postgrex, :query!, ["SET application_name = 'dialectic'", []]},
    prepare: :unnamed

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  host = System.get_env("PHX_HOST") || "rationalgrid.ai"
  port = String.to_integer(System.get_env("PORT") || "4000")

  config :dialectic, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :dialectic, DialecticWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0},
      port: port
    ],
    check_origin: [
      "https://#{host}",
      "https://rationalgrid.ai",
      "https://www.rationalgrid.ai",
      "https://mudg.fly.dev"
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :dialectic, DialecticWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :dialectic, DialecticWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.

  # ## Configuring the mailer
  #
  # In production you need to configure the mailer to use a different adapter.
  # Also, you may need to configure the Swoosh API client of your choice if you
  # are not using SMTP. Here is an example of the configuration:
  #
  #     config :dialectic, Dialectic.Mailer,
  #       adapter: Swoosh.Adapters.Mailgun,
  #       api_key: System.get_env("MAILGUN_API_KEY"),
  #       domain: System.get_env("MAILGUN_DOMAIN")
  #
  # For this example you need include a HTTP client required by Swoosh API client.
  # Swoosh supports Hackney and Finch out of the box:
  #
  #     config :swoosh, :api_client, Swoosh.ApiClient.Hackney
  #
  # See https://hexdocs.pm/swoosh/Swoosh.html#module-installation for details.
end

if api_key = System.get_env("RESEND_API_KEY") do
  config :dialectic, Dialectic.Mailer,
    adapter: Swoosh.Adapters.Resend,
    api_key: api_key
end

# Configure Google OAuth at runtime
google_client_id = System.get_env("GOOGLE_CLIENT_ID")
google_client_secret = System.get_env("GOOGLE_CLIENT_SECRET")

if google_client_id && google_client_secret do
  config :ueberauth, Ueberauth.Strategy.Google.OAuth,
    client_id: google_client_id,
    client_secret: google_client_secret
end
