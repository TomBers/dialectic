defmodule DialecticWeb.SiteNavigation do
  use DialecticWeb, :html

  attr :current_user, :any, required: true
  attr :active_path, :string, required: true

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
            href={~p"/my/learning"}
            label="My Learning"
            icon="hero-book-open"
            active={@active_path == "/my/learning"}
          />
        <% else %>
          <.nav_link
            id="guide-nav-link"
            href={~p"/intro/how"}
            label="Guide"
            icon="hero-book-open"
            compact
            active={@active_path == "/intro/how"}
          />
          <.nav_link
            id="about-nav-link"
            href={~p"/about"}
            label="About"
            icon="hero-information-circle"
            compact
            active={@active_path == "/about"}
          />
        <% end %>

        <.nav_link
          id="community-nav-link"
          href={~p"/community"}
          label="Community"
          icon="hero-user-group"
          active={@active_path == "/community"}
        />

        <.nav_link
          id="ai-assistants-nav-link"
          href={~p"/features/ai-assistants"}
          label="AI assistants"
          icon="hero-sparkles"
          compact
          active={@active_path == "/features/ai-assistants"}
        />

        <.link
          :if={@current_user}
          id="desktop-new-grid-nav-link"
          href={~p"/my/learning?new=true"}
          aria-label="Create a grid"
          title="Create a grid"
          class="daisy-btn daisy-btn-primary daisy-btn-sm ml-auto h-8 shrink-0 gap-1.5 px-1.5 text-xs font-semibold focus-visible:outline-primary sm:px-3"
        >
          <.icon name="hero-plus" class="h-4 w-4" />
          <span class="sm:hidden">Create</span>
          <span class="hidden sm:inline">Create a grid</span>
        </.link>

        <.nav_link
          :if={@current_user && @mcp_testing?}
          id="mcp-testing-nav-link"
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
            class={[
              "daisy-btn daisy-btn-ghost daisy-btn-sm h-8 shrink-0 gap-1.5 px-1.5 text-xs text-muted-content hover:text-base-content focus-visible:outline-primary md:px-2.5",
              @active_path in [
                "/u/#{@current_user.username}",
                "/activity",
                "/users/settings",
                "/intro/how",
                "/about",
                "/admin/curated"
              ] && "text-base-content"
            ]}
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
              <.account_link
                id="account-profile-link"
                href={~p"/u/#{@current_user.username}"}
                label="My Profile"
                icon="hero-user-circle"
                active={@active_path == "/u/#{@current_user.username}"}
              />
              <.account_link
                id="account-activity-link"
                href={~p"/activity"}
                label="Activity"
                icon="hero-bolt"
                active={@active_path == "/activity"}
              />
              <.account_link
                id="account-settings-link"
                href={~p"/users/settings"}
                label="Settings"
                icon="hero-cog-6-tooth"
                active={@active_path == "/users/settings"}
              />
              <.account_link
                id="account-connections-link"
                href={~p"/users/connections"}
                label="My connected apps"
                icon="hero-link"
                active={@active_path == "/users/connections"}
              />
              <li aria-hidden="true" class="my-1 border-t border-line"></li>
              <.account_link
                id="account-guide-link"
                href={~p"/intro/how"}
                label="Guide"
                icon="hero-book-open"
                active={@active_path == "/intro/how"}
              />
              <.account_link
                id="account-thinking-tools-link"
                href={~p"/features/thinking-tools"}
                label="Thinking tools"
                icon="hero-light-bulb"
                active={@active_path == "/features/thinking-tools"}
              />
              <.account_link
                id="account-about-link"
                href={~p"/about"}
                label="About"
                icon="hero-information-circle"
                active={@active_path == "/about"}
              />
              <.account_link
                :if={@current_user.is_admin}
                id="account-curate-link"
                href={~p"/admin/curated"}
                label="Admin dashboard"
                icon="hero-chart-bar-square"
                active={@active_path == "/admin/curated"}
              />
              <li aria-hidden="true" class="my-1 border-t border-line"></li>
              <li>
                <.link
                  id="account-log-out-link"
                  href={~p"/users/log_out"}
                  method="delete"
                  class="min-h-11 gap-3 rounded-lg px-3 py-2 md:min-h-9"
                >
                  <.icon name="hero-arrow-right-on-rectangle" class="size-4" /> Log out
                </.link>
              </li>
            </ul>
          </div>
        <% else %>
          <.link
            id="global-sign-up-link"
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
  attr :href, :string, required: true
  attr :label, :string, required: true
  attr :icon, :string, default: nil
  attr :compact, :boolean, default: false
  attr :wide_label, :boolean, default: false
  attr :active, :boolean, default: false

  defp nav_link(assigns) do
    ~H"""
    <.link
      id={@id}
      href={@href}
      aria-label={@label}
      title={@label}
      aria-current={if @active, do: "page"}
      class={[
        "daisy-btn daisy-btn-sm h-8 shrink-0 gap-1.5 px-1.5 text-xs font-medium focus-visible:outline-primary sm:px-2.5",
        if(@active,
          do: "daisy-btn-soft daisy-btn-primary bg-primary/12 text-primary",
          else: "daisy-btn-ghost text-muted-content hover:text-base-content"
        )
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

  defp account_link(assigns) do
    ~H"""
    <li>
      <.link
        id={@id}
        href={@href}
        aria-label={@label}
        aria-current={if @active, do: "page"}
        class={[
          "min-h-11 gap-3 rounded-lg px-3 py-2 md:min-h-9",
          @active && "daisy-menu-active bg-primary/12 font-semibold text-primary"
        ]}
      >
        <.icon name={@icon} class="size-4" /> {@label}
      </.link>
    </li>
    """
  end
end
