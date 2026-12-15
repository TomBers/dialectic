defmodule DialecticWeb.SiteNavigation do
  use DialecticWeb, :html

  attr :current_user, :any, required: true
  attr :active_path, :string, required: true

  attr :live_navigation, :boolean, default: false

  def nav(assigns) do
    assigns = assign(assigns, :mcp_testing?, Application.get_env(:dialectic, :dev_routes, false))

    ~H"""
    <nav
      id="site-navigation"
      aria-label="Main navigation"
      class="daisy-navbar mx-auto h-full min-h-0 w-full max-w-7xl flex-nowrap gap-1.5 px-2 py-0 text-xs sm:gap-3 sm:px-4"
    >
      <.link
        href={~p"/"}
        navigate={if @live_navigation, do: ~p"/"}
        aria-label="RationalGrid home"
        class="daisy-btn daisy-btn-ghost daisy-btn-sm h-8 shrink-0 gap-2 px-1 text-base-content focus-visible:outline-primary"
      >
        <img src={~p"/images/brandmark.svg"} alt="" width="40" height="40" class="h-5 w-5" />
        <span class="hidden font-semibold tracking-tight sm:inline">RationalGrid</span>
      </.link>

      <div
        id="site-navigation-links"
        class="flex min-w-0 flex-1 items-center gap-0.5 sm:gap-1"
      >
        <%= if @current_user do %>
          <.nav_link
            id="my-learning-nav-link"
            live={@live_navigation}
            href={~p"/my/learning"}
            label="My Learning"
            icon="hero-book-open"
            active={@active_path == "/my/learning"}
          />
        <% else %>
          <.nav_link
            id="guide-nav-link"
            live={@live_navigation}
            href={~p"/intro/how"}
            label="Guide"
            icon="hero-book-open"
            compact
            active={@active_path == "/intro/how"}
          />
          <.nav_link
            id="about-nav-link"
            live={@live_navigation}
            href={~p"/about"}
            label="About"
            icon="hero-information-circle"
            compact
            active={@active_path == "/about"}
          />
        <% end %>

        <.nav_link
          id="community-nav-link"
          live={@live_navigation}
          href={~p"/community"}
          label="Community"
          icon="hero-user-group"
          active={@active_path == "/community"}
        />

        <.nav_link
          id="ai-assistants-nav-link"
          live={@live_navigation}
          href={~p"/features/ai-assistants"}
          label="AI assistants"
          icon="hero-sparkles"
          compact
          active={@active_path == "/features/ai-assistants"}
        />

        <.link
          :if={@current_user}
          id="desktop-new-grid-nav-link"
          navigate={if @live_navigation, do: ~p"/my/learning?new=true"}
          href={~p"/my/learning?new=true"}
          aria-label="Create a grid"
          title="Create a grid"
          class="daisy-btn daisy-btn-ghost daisy-btn-sm ml-auto h-8 shrink-0 gap-1.5 border-line px-1.5 text-xs font-medium text-base-content shadow-none hover:border-strong-line hover:bg-base-200 focus-visible:outline-primary sm:px-2.5"
        >
          <.icon name="hero-plus" class="size-4 text-primary" />
          <span class="sm:hidden">Create</span>
          <span class="hidden sm:inline">Create a grid</span>
        </.link>

        <.nav_link
          :if={@current_user && @mcp_testing?}
          id="mcp-testing-nav-link"
          live={@live_navigation}
          href={~p"/users/connections#mcp-testing"}
          label="MCP testing"
          icon="hero-command-line"
          compact
          wide_label
          active={@active_path == "/users/connections"}
        />

        <%= if @current_user do %>
          <button
            id="account-menu-toggle"
            type="button"
            popovertarget="account-menu"
            aria-controls="account-menu"
            aria-label="Account"
            title="Account"
            class="daisy-btn daisy-btn-ghost daisy-btn-sm h-8 shrink-0 gap-1.5 px-1.5 text-xs text-muted-content hover:text-base-content focus-visible:outline-primary md:px-2.5"
          >
            <.icon name="hero-user-circle" class="h-4 w-4" />
            <span class="hidden md:inline">Account</span>
            <.icon name="hero-chevron-down" class="hidden size-3.5 md:block" />
          </button>

          <div
            id="account-menu"
            popover="auto"
            class="fixed bottom-auto left-auto top-12 m-0 max-h-[calc(100dvh-3.5rem)] w-60 max-w-[calc(100vw-1rem)] overflow-y-auto overscroll-contain rounded-box border border-line bg-base-100 p-1.5 text-base-content shadow-xl"
          >
            <ul class="daisy-menu w-full gap-0.5 p-0" aria-label="Account links">
              <.account_links
                current_user={@current_user}
                active_path={@active_path}
                live={@live_navigation}
              />
            </ul>
          </div>
        <% else %>
          <.link
            id="global-sign-up-link"
            data-home-registration={~p"/users/register?#{%{return_to: ~p"/my/learning?new=true"}}"}
            data-registration={~p"/users/register"}
            href={
              if @active_path == "/",
                do: ~p"/users/register?#{%{return_to: ~p"/my/learning?new=true"}}",
                else: ~p"/users/register"
            }
            data-preserve-auth-return={if @active_path == "/", do: "false"}
            data-analytics-event="sign_up_cta_clicked"
            data-analytics-location="global_navigation"
            class="daisy-btn daisy-btn-primary daisy-btn-sm ml-auto h-8 shrink-0 px-2 text-xs focus-visible:outline-primary sm:px-3"
          >Sign up free</.link>
          <.nav_link
            id="log-in-nav-link"
            href={~p"/users/log_in"}
            label="Log in"
            active={@active_path == "/users/log_in"}
          />
        <% end %>
      </div>
    </nav>
    """
  end

  attr :id, :string, required: true
  attr :current_user, :any, required: true

  def workspace_menu(assigns) do
    assigns = assign(assigns, :mcp_testing?, Application.get_env(:dialectic, :dev_routes, false))

    ~H"""
    <div class="workspace-site-menu shrink-0">
      <button
        id={@id <> "-toggle"}
        type="button"
        popovertarget={@id}
        aria-controls={@id}
        aria-label="RationalGrid navigation"
        title="RationalGrid navigation"
        class="daisy-btn daisy-btn-ghost h-auto workspace-action flex-row gap-1 whitespace-nowrap"
      >
        <img src={~p"/images/brandmark.svg"} alt="" width="40" height="40" class="size-5" />
        <span class="hidden font-semibold text-base-content lg:inline">RationalGrid</span>
        <.icon name="hero-chevron-down" class="size-3" />
      </button>
      <nav
        id={@id}
        popover="auto"
        aria-label="Main navigation"
        class="workspace-site-links rounded-box border border-line bg-base-100 p-1.5 text-base-content shadow-xl"
      >
        <ul class="daisy-menu w-full gap-0.5 p-0">
          <.menu_link live id={@id <> "-home"} href={~p"/"} label="Home" icon="hero-home" />
          <.menu_link
            :if={@current_user}
            id={@id <> "-learning"}
            live
            href={~p"/my/learning"}
            label="My Learning"
            icon="hero-book-open"
          />
          <.menu_link
            id={@id <> "-community"}
            live
            href={~p"/community"}
            label="Community"
            icon="hero-user-group"
          />
          <.menu_link
            :if={@current_user}
            id={@id <> "-create"}
            live
            href={~p"/my/learning?new=true"}
            label="Create a grid"
            icon="hero-plus"
          />
          <.menu_link
            id={@id <> "-ai-assistants"}
            live
            href={~p"/features/ai-assistants"}
            label="AI assistants"
            icon="hero-sparkles"
          />
          <.menu_link
            :if={@current_user && @mcp_testing?}
            id={@id <> "-mcp-testing"}
            live
            href={~p"/users/connections#mcp-testing"}
            label="MCP testing"
            icon="hero-command-line"
          />
          <%= if @current_user do %>
            <li class="daisy-menu-title border-t border-line px-3 py-2">Account</li>
            <.account_links current_user={@current_user} id_prefix={@id <> "-"} live />
          <% else %>
            <.menu_link
              id={@id <> "-guide"}
              live
              href={~p"/intro/how"}
              label="Guide"
              icon="hero-book-open"
            />
            <.menu_link
              id={@id <> "-about"}
              live
              href={~p"/about"}
              label="About"
              icon="hero-information-circle"
            />
            <.menu_link
              id={@id <> "-login"}
              href={~p"/users/log_in"}
              label="Log in"
              icon="hero-arrow-right-on-rectangle"
            />
            <.menu_link
              id={@id <> "-register"}
              href={~p"/users/register"}
              label="Sign up free"
              icon="hero-user-plus"
              data-analytics-event="sign_up_cta_clicked"
              data-analytics-location="global_navigation"
            />
          <% end %>
        </ul>
      </nav>
      <.link
        navigate={~p"/"}
        aria-label="RationalGrid home"
        title="RationalGrid home"
        class="workspace-site-home daisy-btn daisy-btn-ghost h-auto workspace-action"
      >
        <img src={~p"/images/brandmark.svg"} alt="" width="40" height="40" class="size-5" />
      </.link>
    </div>
    """
  end

  attr :current_user, :any, required: true
  attr :active_path, :string, default: nil
  attr :id_prefix, :string, default: ""
  attr :live, :boolean, required: true

  defp account_links(assigns) do
    ~H"""
    <.menu_link
      id={@id_prefix <> "account-profile-link"}
      live={@live}
      href={~p"/u/#{@current_user.username}"}
      label="My Profile"
      icon="hero-user-circle"
      active={@active_path == "/u/#{@current_user.username}"}
    />
    <.menu_link
      id={@id_prefix <> "account-activity-link"}
      live={@live}
      href={~p"/activity"}
      label="Activity"
      icon="hero-bolt"
      active={@active_path == "/activity"}
    />
    <.menu_link
      id={@id_prefix <> "account-settings-link"}
      live={@live}
      href={~p"/users/settings"}
      label="Settings"
      icon="hero-cog-6-tooth"
      active={@active_path == "/users/settings"}
    />
    <.menu_link
      id={@id_prefix <> "account-connections-link"}
      live={@live}
      href={~p"/users/connections"}
      label="My connected apps"
      icon="hero-link"
      active={@active_path == "/users/connections"}
    />
    <li aria-hidden="true" class="my-1 border-t border-line"></li>
    <.menu_link
      id={@id_prefix <> "account-guide-link"}
      live={@live}
      href={~p"/intro/how"}
      label="Guide"
      icon="hero-book-open"
      active={@active_path == "/intro/how"}
    />
    <.menu_link
      id={@id_prefix <> "account-thinking-tools-link"}
      live={@live}
      href={~p"/features/thinking-tools"}
      label="Thinking tools"
      icon="hero-light-bulb"
      active={@active_path == "/features/thinking-tools"}
    />
    <.menu_link
      id={@id_prefix <> "account-about-link"}
      live={@live}
      href={~p"/about"}
      label="About"
      icon="hero-information-circle"
      active={@active_path == "/about"}
    />
    <.menu_link
      :if={@current_user.is_admin}
      id={@id_prefix <> "account-curate-link"}
      href={~p"/admin/curated"}
      label="Admin dashboard"
      icon="hero-chart-bar-square"
      active={@active_path == "/admin/curated"}
    />
    <li aria-hidden="true" class="my-1 border-t border-line"></li>
    <li>
      <.link
        id={@id_prefix <> "account-log-out-link"}
        href={~p"/users/log_out"}
        method="delete"
        class="min-h-11 gap-3 rounded-lg px-3 py-2 md:min-h-9"
      >
        <.icon name="hero-arrow-right-on-rectangle" class="size-4" /> Log out
      </.link>
    </li>
    """
  end

  attr :id, :string, required: true
  attr :href, :string, required: true
  attr :label, :string, required: true
  attr :icon, :string, default: nil
  attr :compact, :boolean, default: false
  attr :wide_label, :boolean, default: false
  attr :active, :boolean, default: false

  attr :live, :boolean, default: false

  defp nav_link(assigns) do
    ~H"""
    <.link
      id={@id}
      href={@href}
      navigate={if @live, do: @href}
      aria-label={@label}
      data-site-page
      title={@label}
      aria-current={if @active, do: "page"}
      class={[
        "daisy-btn daisy-btn-sm h-8 shrink-0 gap-1.5 px-1.5 text-xs font-medium focus-visible:outline-primary sm:px-2.5",
        "daisy-btn-ghost text-muted-content hover:text-base-content aria-[current=page]:bg-primary/12 aria-[current=page]:text-primary aria-[current=page]:font-semibold"
      ]}
    >
      <.icon
        :if={@icon}
        name={@icon}
        class={["size-4 shrink-0", !@compact && "min-[380px]:hidden lg:inline-block"]}
      />
      <span class={[
        @wide_label && "hidden lg:inline",
        @compact && !@wide_label && "hidden sm:inline",
        !@compact && @icon && "hidden min-[380px]:inline"
      ]}>
        {@label}
      </span>
    </.link>
    """
  end

  attr :id, :string, required: true
  attr :href, :string, required: true
  attr :label, :string, required: true
  attr :icon, :string, required: true
  attr :active, :boolean, default: false

  attr :rest, :global

  attr :live, :boolean, default: false

  defp menu_link(assigns) do
    ~H"""
    <li>
      <.link
        id={@id}
        href={@href}
        navigate={if @live, do: @href}
        aria-label={@label}
        data-site-page
        aria-current={if @active, do: "page"}
        class={[
          "min-h-11 gap-3 rounded-lg px-3 py-2 md:min-h-9",
          "aria-[current=page]:bg-primary/12 aria-[current=page]:font-semibold aria-[current=page]:text-primary"
        ]}
        {@rest}
      >
        <.icon name={@icon} class="size-4" /> {@label}
      </.link>
    </li>
    """
  end
end
