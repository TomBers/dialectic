defmodule DialecticWeb.Router do
  use DialecticWeb, :router

  import DialecticWeb.UserAuth

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :ensure_llm_actor_id
    plug :fetch_live_flash
    plug :put_root_layout, html: {DialecticWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :fetch_current_user
  end

  pipeline :share_image do
    plug :accepts, ["svg"]
    plug :fetch_session
    plug :fetch_current_user
    plug DialecticWeb.Plugs.RateLimiter, type: :api
    plug :put_secure_browser_headers
  end

  pipeline :auth do
    plug DialecticWeb.Plugs.AuthReturn
    plug DialecticWeb.Plugs.RateLimiter, type: :auth
  end

  pipeline :api do
    plug :accepts, ["json"]
    plug DialecticWeb.Plugs.RateLimiter, type: :api
  end

  pipeline :mcp_api do
    plug :accepts, ["json"]
  end

  pipeline :browser_api do
    plug :accepts, ["json"]
    plug :fetch_session
    plug :fetch_current_user
    plug :protect_from_forgery
  end

  pipeline :no_store do
    plug :put_secure_browser_headers, %{"cache-control" => "no-store", "pragma" => "no-cache"}
  end

  pipeline :health do
    plug :accepts, ["json"]
  end

  scope "/", DialecticWeb do
    pipe_through :api

    get "/.well-known/oauth-authorization-server", McpOAuthController, :metadata
    post "/oauth/token", McpOAuthController, :token, log: false
    post "/oauth/revoke", McpOAuthController, :revoke, log: false
  end

  scope "/", DialecticWeb do
    pipe_through :mcp_api

    match :*, "/mcp", McpGatewayController, :forward, log: false
    get "/.well-known/oauth-protected-resource", McpGatewayController, :forward
    get "/.well-known/oauth-protected-resource/mcp", McpGatewayController, :forward

    post "/api/mcp/grids", McpGridController, :create, log: false
    get "/api/mcp/capabilities", McpGridController, :capabilities
    get "/api/mcp/exploration-tools", McpGridController, :exploration_tools
    post "/api/mcp/explorations", McpGridController, :start_exploration, log: false
    post "/api/mcp/explorations/guided", McpGridController, :guided_exploration, log: false
    get "/api/mcp/grids", McpGridController, :index
    get "/api/mcp/operations/:request_id", McpGridController, :operation
    post "/api/mcp/grids/:slug/visibility", McpGridController, :visibility, log: false
    post "/api/mcp/grids/:slug/actions", McpGridController, :apply_action, log: false
    post "/api/mcp/grids/:slug/nodes", McpGridController, :add_idea, log: false
    get "/api/mcp/grids/:slug/nodes/:node_id", McpGridController, :node
    get "/api/mcp/grids/:slug/export", McpGridController, :export
    get "/api/mcp/grids/:slug", McpGridController, :show
  end

  scope "/", DialecticWeb do
    pipe_through [:browser, :require_authenticated_user, :auth]

    get "/oauth/authorize", McpOAuthController, :authorize, log: false
    post "/oauth/authorize", McpOAuthController, :decide, log: false
    delete "/users/connections/:id", McpOAuthController, :disconnect
  end

  scope "/", DialecticWeb do
    pipe_through [:browser, :require_authenticated_user, :auth, :no_store]
    live "/users/connections", ConnectionsLive
  end

  scope "/", DialecticWeb do
    pipe_through [:api, :auth]
    post "/oauth/register", McpOAuthController, :register, log: false
  end

  # Health check endpoints (no rate limiting)
  scope "/health", DialecticWeb do
    pipe_through :health

    get "/", HealthController, :check
    get "/deep", HealthController, :deep
  end

  # Sitemap for search engine discovery (no session/CSRF needed)
  scope "/", DialecticWeb do
    get "/sitemap.xml", SitemapController, :index
    get "/sitemap-pages.xml", SitemapController, :pages
    get "/sitemap-grids.xml", SitemapController, :grids
    get "/sitemap-topics.xml", SitemapController, :topics
  end

  scope "/", DialecticWeb do
    pipe_through :share_image

    get "/g/:graph_name/share-card.svg", HighlightShareImageController, :graph
    get "/g/:graph_name/highlights/:id/share-card.svg", HighlightShareImageController, :show
  end

  scope "/", DialecticWeb do
    pipe_through :browser
    live "/", HomeLive
    live "/features/thinking-tools", GuideLive, :thinking_tools
    live "/features/ai-assistants", AiAssistantsLive
    live "/ambassadors", AmbassadorLive
    get "/my/ideas", PageController, :my_graphs
    get "/view_all/graphs", PageController, :view_all
    post "/graphs/:title/generate_tags", PageController, :generate_tags
    post "/conversation", PageController, :create
    # get "/intro/what", PageController, :what
    live "/intro/how", GuideLive, :guide
    live "/intro/ai", GuideLive, :ai_exploration
    get "/compare", ComparisonController, :index
    get "/compare/:slug", ComparisonController, :show

    live "/inspiration", InspirationLive
    live "/about", AboutLive
    live "/community", CommunityLive
    live "/questions/does-ai-make-us-better-thinkers", QuestionLive
    get "/search", PageController, :community_search
    live "/gallery", InfographicGalleryLive

    # Slug-based routes
    live "/g/:graph_name/graph", GraphLive
    live "/g/:graph_name", OutlineGraphLive
    get "/api/graphs/md/:graph_name", PageController, :graph_md
    get "/api/graphs/json/:graph_name", PageController, :graph_json_extract

    live "/u/:username", UserProfileLive
  end

  # Other scopes may use custom stacks.
  scope "/api", DialecticWeb do
    pipe_through :api

    get "/public/grids", PublicGridController, :index
    get "/public/grids/:slug", PublicGridController, :show

    get "/promotion/grids", PromotionMaterialController, :index
    get "/promotion/grids/:graph_name", PromotionMaterialController, :show
  end

  scope "/api", DialecticWeb do
    pipe_through :browser_api

    resources "/highlights", HighlightController, except: [:new, :edit]
  end

  # Enable LiveDashboard and Swoosh mailbox preview in development
  if Application.compile_env(:dialectic, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: DialecticWeb.Telemetry
      get "/mcp-preview", DialecticWeb.McpPreviewDemoController, :index
      get "/mcp-preview/widget", DialecticWeb.McpPreviewDemoController, :widget
      forward "/mailbox", Plug.Swoosh.MailboxPreview
    end
  end

  ## Authentication routes

  scope "/", DialecticWeb do
    pipe_through [:browser, :redirect_if_user_is_authenticated, :auth]

    live_session :redirect_if_user_is_authenticated,
      on_mount: [{DialecticWeb.UserAuth, :redirect_if_user_is_authenticated}] do
      live "/users/register", UserRegistrationLive, :new
      live "/users/log_in", UserLoginLive, :new
      live "/users/reset_password", UserForgotPasswordLive, :new
      live "/users/reset_password/:token", UserResetPasswordLive, :edit
    end

    post "/users/log_in", UserSessionController, :create
  end

  # OAuth routes
  scope "/auth", DialecticWeb do
    pipe_through [:browser, :auth]

    get "/:provider", AuthController, :request
    get "/:provider/callback", AuthController, :callback
  end

  scope "/", DialecticWeb do
    pipe_through [:browser, :require_authenticated_user]

    live "/my/learning", LearningLive
    live "/users/settings", UserSettingsLive, :edit
    live "/activity", ActivityLive

    live_session :require_authenticated_user,
      on_mount: [{DialecticWeb.UserAuth, :ensure_authenticated}] do
      live "/users/settings/confirm_email/:token", UserSettingsLive, :confirm_email
      live "/admin/curated", AdminCuratedLive
      live "/admin/graphs/import", AdminGraphImportLive
    end
  end

  scope "/", DialecticWeb do
    pipe_through [:browser]

    delete "/users/log_out", UserSessionController, :delete

    live_session :current_user,
      on_mount: [{DialecticWeb.UserAuth, :mount_current_user}] do
      live "/users/confirm/:token", UserConfirmationLive, :edit
      live "/users/confirm", UserConfirmationInstructionsLive, :new
    end
  end

  defp ensure_llm_actor_id(conn, _opts) do
    case get_session(conn, :llm_actor_id) do
      actor_id when is_binary(actor_id) and actor_id != "" ->
        conn

      _missing ->
        actor_id = :crypto.strong_rand_bytes(18) |> Base.url_encode64(padding: false)
        put_session(conn, :llm_actor_id, actor_id)
    end
  end
end
