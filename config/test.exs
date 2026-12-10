import Config

config :dialectic, Oban, testing: :manual
config :req, :default_options, adapter: Dialectic.Test.NoNetwork

config :dialectic, Dialectic.Workers.VisibilityVerificationWorker,
  req_options: [plug: {Req.Test, Dialectic.Workers.VisibilityVerificationWorker}]

config :dialectic, sync_tasks_for_testing: true

config :dialectic, :sitemap_page_size, 10

# Mock LLM requests
config :dialectic, :llm_req_options, plug: Dialectic.Test.LLMTestPlug
config :dialectic, :llm_stream_client, Dialectic.Test.NoNetwork

# Stub Google Forms HTTP calls in tests
config :dialectic, Dialectic.Feedback, req_plug: {Req.Test, Dialectic.Feedback}

config :dialectic, Dialectic.Ambassadors,
  form_url: "https://docs.google.com/forms/d/e/ambassador-test/formResponse",
  email_entry: "entry.100",
  role_entry: "entry.200",
  req_plug: {Req.Test, Dialectic.Ambassadors}

# No-op auto-tagger for tests
config :dialectic, :auto_tagger_module, Dialectic.Test.AutoTaggerTest

# Only in tests, remove the complexity from the password hashing algorithm
config :bcrypt_elixir, :log_rounds, 1

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :dialectic, Dialectic.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "dialectic_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :dialectic, DialecticWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "kDap5Jvo+nsL2EQAqASSgg8mlxE5wSm5q+QR21lSmAeVHJkpXFCHZ8V1mV80HkT7",
  server: false

# In test we don't send emails
config :dialectic, Dialectic.Mailer, adapter: Swoosh.Adapters.Test

# Disable swoosh api client as it is only required for production adapters
config :swoosh, :api_client, false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true
