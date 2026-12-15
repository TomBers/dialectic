defmodule DialecticWeb.UserProfileLive do
  use DialecticWeb, :live_view

  on_mount {DialecticWeb.UserAuth, :mount_current_user}

  alias Dialectic.Accounts
  alias Dialectic.Accounts.User
  alias Dialectic.Accounts.ProfileBanner
  alias Dialectic.Accounts.ProfileLinks
  alias Dialectic.Follows
  alias Dialectic.PublicProfile
  import DialecticWeb.GridCardComp, only: [created_label: 1]

  @public_origin "https://rationalgrid.ai"

  @impl true
  def mount(%{"username" => username}, _session, socket) do
    case Accounts.get_user_for_profile(username) do
      nil ->
        {:ok,
         socket
         |> put_flash(:error, "User not found.")
         |> redirect(to: ~p"/")}

      profile_user ->
        name = User.effective_username(profile_user)
        profile_path = profile_user_path(profile_user)
        viewer = socket.assigns.current_user

        description =
          case String.trim(profile_user.bio || "") do
            "" -> "Explore #{name}’s public questions and follow their thinking on RationalGrid."
            bio -> String.slice(bio, 0, 180)
          end

        {:ok,
         socket
         |> assign(
           page_title: "#{name} — Public thinking on RationalGrid",
           page_description: description,
           canonical_url: @public_origin <> profile_path,
           og_type: "profile",
           og_image: @public_origin <> ~p"/images/rationalgrid-social.png",
           profile_path: profile_path,
           profile_user: profile_user,
           effective_username: name,
           avatar_url: profile_user.avatar_path,
           profile_banner_url: effective_banner_url(profile_user),
           profile_links: ProfileLinks.display_links(profile_user.profile_links),
           is_own_profile?: !is_nil(viewer) and viewer.id == profile_user.id,
           following_profile?: following_profile?(viewer, profile_user)
         )
         |> refresh_social_stats()
         |> stream_configure(:public_grids, dom_id: &"profile-public-grid-row-#{&1.slug}")
         |> stream_configure(:featured_grids, dom_id: &"profile-featured-grid-#{&1.graph.slug}"),
         layout: false}
    end
  end

  @impl true
  def handle_params(params, _uri, socket) do
    filters =
      for {key, value} <- Map.take(params, ~w(q topic page)),
          is_binary(value),
          into: %{},
          do: {key, String.slice(value, 0, 120)}

    {:noreply, load_profile(socket, filters)}
  end

  defp load_profile(socket, params) do
    results = PublicProfile.browse(socket.assigns.profile_user, params)
    filters = %{"q" => results.search, "topic" => results.topic, "page" => results.page}

    socket
    |> assign(Map.drop(results, [:grids, :featured]))
    |> assign(
      filters: filters,
      search_form: to_form(%{"q" => results.search}),
      return_path: browse_path(socket.assigns.profile_path, filters),
      featured_count: length(results.featured)
    )
    |> stream(:public_grids, results.grids, reset: true)
    |> stream(:featured_grids, results.featured, reset: true)
  end

  defp browse_path(path, filters) do
    params = Map.reject(filters, fn {k, v} -> v in [nil, ""] or (k == "page" and v == 1) end)
    if params == %{}, do: path, else: path <> "?" <> URI.encode_query(params)
  end

  defp topic_path(path, filters, tag) do
    browse_path(path, %{filters | "topic" => tag, "page" => 1})
  end

  @impl true
  def handle_event("search", %{"q" => term}, socket) when is_binary(term) do
    filters = %{socket.assigns.filters | "q" => String.slice(term, 0, 120), "page" => 1}

    {:noreply,
     push_patch(socket, to: browse_path(socket.assigns.profile_path, filters), replace: true)}
  end

  def handle_event(
        "set_pin",
        %{"slug" => slug, "pin" => pin},
        %{assigns: %{is_own_profile?: true}} = socket
      )
      when is_binary(slug) and pin in ["true", "false"] do
    case PublicProfile.set_pin(socket.assigns.current_user, slug, pin == "true") do
      {:ok, _} ->
        message = if pin == "true", do: "Pinned to Start here.", else: "Unpinned from Start here."
        {:noreply, socket |> load_profile(socket.assigns.filters) |> put_flash(:info, message)}

      {:error, :limit} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Unpin a grid before choosing another. You can pin up to three."
         )}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "That public grid is no longer available.")}
    end
  end

  def handle_event("set_pin", _, socket), do: {:noreply, socket}

  @impl true
  def handle_event("follow_profile", _params, socket) do
    current_user = socket.assigns.current_user
    profile_user = socket.assigns.profile_user

    case Follows.follow_user(current_user, profile_user) do
      {:ok, _follow} ->
        {:noreply,
         socket
         |> assign(:following_profile?, true)
         |> refresh_social_stats()
         |> put_flash(:info, "Following #{profile_user.username}. See updates in Activity.")}

      {:error, :unauthenticated} ->
        {:noreply, put_flash(socket, :error, "Log in to follow profiles.")}

      {:error, _reason} ->
        {:noreply, put_flash(socket, :error, "Could not follow this profile.")}
    end
  end

  @impl true
  def handle_event("unfollow_profile", _params, socket) do
    current_user = socket.assigns.current_user
    profile_user = socket.assigns.profile_user

    case Follows.unfollow_user(current_user, profile_user) do
      {:ok, _count} ->
        {:noreply,
         socket
         |> assign(:following_profile?, false)
         |> refresh_social_stats()
         |> put_flash(:info, "You’ve unfollowed #{profile_user.username}.")}

      {:error, :unauthenticated} ->
        {:noreply, put_flash(socket, :error, "Log in to manage followed profiles.")}
    end
  end

  defp profile_link_icon(%{kind: "email"}), do: "hero-envelope"
  defp profile_link_icon(_), do: "hero-link"

  defp effective_banner_url(%User{banner_path: path}) when is_binary(path) and path != "",
    do: path

  defp effective_banner_url(%User{profile_banner: banner}), do: ProfileBanner.url(banner)

  defp following_profile?(%User{} = current_user, %User{} = profile_user) do
    current_user.id != profile_user.id and Follows.following_user?(current_user, profile_user)
  end

  defp following_profile?(_current_user, _profile_user), do: false

  defp refresh_social_stats(socket) do
    profile_user = socket.assigns.profile_user

    socket
    |> assign(:following_users, Follows.list_user_following_users(profile_user))
    |> assign(:follower_users, Follows.list_user_followers(profile_user))
  end

  defp show_social_modal(type) when type in ["following", "followers"] do
    other_type = if type == "following", do: "followers", else: "following"
    panel_title = "profile-social-#{type}-panel-title"

    %JS{}
    |> JS.add_class("hidden", to: "#profile-social-#{other_type}-panel")
    |> JS.remove_class("hidden", to: "#profile-social-#{type}-panel")
    |> JS.set_attribute({"aria-labelledby", panel_title},
      to: "#profile-social-modal [role='dialog']"
    )
    |> show_modal("profile-social-modal")
  end

  defp profile_user_path(%User{} = user), do: ~p"/u/#{User.effective_username(user)}"

  defp user_initial(%User{} = user) do
    user
    |> User.effective_username()
    |> String.first()
    |> String.upcase()
  end

  defp social_users_panel(assigns) do
    ~H"""
    <div id={@id} class={["profile-social-panel", @hidden && "hidden"]}>
      <div class="mb-5">
        <p class="text-xs font-semibold uppercase text-info">
          {@effective_username}
        </p>
        <h2 id={"#{@id}-title"} class="mt-1 text-2xl font-semibold text-base-content">
          {@title}
        </h2>
      </div>

      <div id={"#{@id}-users"} class="max-h-[28rem] overflow-y-auto divide-y divide-line">
        <%= if @users == [] do %>
          <div id={"#{@id}-empty"} class="rounded-xl border border-line p-8 text-center">
            <.icon name="hero-user-group" class="mx-auto mb-3 h-10 w-10 text-muted-content" />
            <p class="text-sm text-muted-content">
              {@empty_text}
            </p>
          </div>
        <% else %>
          <%= for user <- @users do %>
            <.link
              navigate={profile_user_path(user)}
              id={"#{@id}-user-#{user.id}"}
              class="flex items-center gap-3 px-1 py-3 transition hover:bg-base-200 sm:px-3"
            >
              <span class="inline-flex h-10 w-10 shrink-0 items-center justify-center overflow-hidden rounded-full bg-neutral text-sm font-semibold text-base-content">
                <%= if user.avatar_path do %>
                  <img
                    src={user.avatar_path}
                    alt={"#{User.effective_username(user)}'s avatar"}
                    class="h-full w-full object-cover"
                  />
                <% else %>
                  {user_initial(user)}
                <% end %>
              </span>
              <span class="min-w-0">
                <span class="block truncate text-sm font-semibold text-base-content">
                  {User.effective_username(user)}
                </span>
                <span
                  :if={user.bio && user.bio != ""}
                  class="block truncate text-xs text-muted-content"
                >
                  {user.bio}
                </span>
              </span>
            </.link>
          <% end %>
        <% end %>
      </div>
    </div>
    """
  end

  defp pin_button(assigns) do
    ~H"""
    <button
      type="button"
      id={@id <> "-pin"}
      phx-click="set_pin"
      phx-value-slug={@graph.slug}
      phx-value-pin={to_string(is_nil(@graph.pinned_at))}
      aria-label={"#{if @graph.pinned_at, do: "Unpin", else: "Pin"} #{@graph.title}"}
      title={if @graph.pinned_at, do: "Remove from Start here", else: "Pin to Start here"}
      class={[
        "inline-flex min-h-10 shrink-0 items-center gap-1.5 rounded-md px-2 text-sm font-medium hover:bg-base-200 hover:text-primary focus-visible:outline-primary",
        if(@graph.pinned_at, do: "text-primary", else: "text-muted-content")
      ]}
    >
      <.icon
        name={if @graph.pinned_at, do: "hero-map-pin-solid", else: "hero-map-pin"}
        class="size-4"
      />
      {if @graph.pinned_at, do: "Unpin", else: "Pin"}
    </button>
    """
  end

  defp preview_label(%{kind: kind, username: name}) when kind in ["question", "user"] do
    label = if kind == "question", do: "Question", else: "Thought"
    if name in [nil, ""], do: label, else: "#{label} from #{name}"
  end

  defp preview_label(_), do: "AI response"

  defp featured_card(assigns) do
    ~H"""
    <article
      id={@id}
      data-role="featured-grid-card"
      class="flex min-w-0 flex-col rounded-xl border border-line bg-base-100 p-5 transition-colors hover:border-primary/60"
    >
      <div class="flex items-center justify-between gap-2 text-sm text-muted-content">
        <span class="inline-flex items-center gap-1.5">
          <.icon name="hero-squares-2x2" class="size-4 text-primary" />
          {profile_idea_count_label(@graph.node_count)}
        </span>
        <.pin_button :if={@owner?} id={@id} graph={@graph} />
      </div>
      <h3 class="mt-3 text-balance font-serif text-2xl font-semibold leading-tight wrap-anywhere">
        <.link
          id={@id <> "-open"}
          navigate={graph_path(@graph, "1", profile: @return_path)}
          class="hover:text-primary focus-visible:outline-primary"
        >{profile_grid_title(@graph)}</.link>
      </h3>
      <.link
        :if={@preview}
        id={@id <> "-preview"}
        navigate={graph_path(@graph, @preview.id, profile: @return_path)}
        class="mt-4 block border-s-2 border-accent/60 ps-3 text-sm leading-6 wrap-anywhere hover:border-accent hover:text-accent focus-visible:outline-primary"
      >
        <span class="mb-1 flex items-center gap-1.5 text-xs font-semibold text-accent">
          <.icon
            name={
              if @preview.kind in ["question", "user"],
                do: "hero-chat-bubble-left",
                else: "hero-sparkles"
            }
            class="size-4 shrink-0"
          />
          {preview_label(@preview)}
        </span>
        {@preview.text}
      </.link>
      <div class="mt-auto flex flex-wrap items-center justify-between gap-2 pt-4">
        <span class="text-xs text-muted-content">{created_label(@graph)}</span>
        <.link
          id={@id <> "-map"}
          navigate={graph_editor_path(@graph, "1", profile: @return_path)}
          aria-label={"Explore #{@graph.title} in Grid view"}
          class="inline-flex min-h-10 items-center gap-1.5 rounded text-sm font-medium text-primary hover:underline focus-visible:outline-primary"
        >
          Explore branches <.icon name="hero-arrow-right" class="size-4" />
        </.link>
      </div>
    </article>
    """
  end

  defp public_grid_row(assigns) do
    ~H"""
    <article
      id={@id}
      data-role="profile-public-grid-row"
      class="flex items-start justify-between gap-2 px-4 py-4 hover:bg-base-200/50 sm:px-5"
    >
      <div class="min-w-0">
        <h3 class="font-serif text-xl font-medium leading-snug wrap-anywhere">
          <.link
            id={@id <> "-open"}
            navigate={graph_path(@graph, "1", profile: @return_path)}
            class="rounded-sm hover:text-primary focus-visible:outline-primary"
          >
            {profile_grid_title(@graph)}
          </.link>
        </h3>
        <div
          data-role="profile-public-grid-meta"
          class="mt-1.5 flex flex-wrap items-center gap-x-3 gap-y-1 text-xs text-muted-content"
        >
          <span>{created_label(@graph)}</span>
          <span>{profile_idea_count_label(@graph.node_count)}</span>
          <.link
            :for={tag <- Enum.take(@graph.tags || [], 3)}
            patch={topic_path(@profile_path, @filters, String.downcase(String.trim(tag)))}
            class="inline-flex min-h-7 items-center gap-1 rounded bg-base-200 px-2 wrap-anywhere hover:text-primary focus-visible:outline-primary"
          >
            <.icon name="hero-tag" class="size-3 shrink-0" />{tag_label(tag)}
          </.link>
        </div>
      </div>
      <.pin_button :if={@owner?} id={@id} graph={@graph} />
    </article>
    """
  end

  defp profile_share(assigns) do
    ~H"""
    <.modal id="profile-share-modal" class="mx-auto max-w-xl">
      <div id="profile-share-hook" phx-hook="Share" phx-update="ignore">
        <h2 id="profile-share-modal-title" class="pe-8 font-serif text-2xl font-semibold">
          Share {@name}’s profile
        </h2>
        <p id="profile-share-modal-description" class="my-4 text-sm leading-6 text-muted-content">
          Anyone with this link can read the public grids. Private grids, saved passages and notes stay private.
        </p>
        <div class="flex flex-wrap items-end gap-2">
          <div class="min-w-0 flex-1 basis-52">
            <.input
              id="profile-share-url"
              type="text"
              name="profile_url"
              label="Public profile link"
              value={@url}
              readonly
              data-share-link-input
              class="daisy-input mt-2 min-h-11 w-full bg-base-200 text-base sm:text-sm"
            />
          </div>
          <button
            type="button"
            id="profile-copy-link"
            data-share-copy={@url}
            data-share-toast="Profile link copied."
            class="daisy-btn daisy-btn-primary min-h-11"
          >
            <span data-copy-icon><.icon name="hero-link" class="size-4" /></span>
            <span data-copy-check class="hidden"><.icon name="hero-check" class="size-4" /></span>
            <span data-copy-label>Copy link</span>
          </button>
        </div>
        <div data-native-share-container hidden class="mt-3">
          <button
            type="button"
            id="profile-native-share"
            data-native-share
            data-share-title={"#{@name} on RationalGrid"}
            data-share-url={@url}
            class="daisy-btn daisy-btn-outline min-h-11 w-full"
          >
            <.icon name="hero-share" class="size-4" /> Share via your apps
          </button>
        </div>
        <p
          id="share-feedback"
          role="status"
          aria-atomic="true"
          class="mt-2 text-sm text-primary data-[state=error]:text-error"
        >
        </p>
      </div>
    </.modal>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.modal id="profile-social-modal" class="mx-auto w-full max-w-2xl">
        <div id="profile-social-modal-panel">
          <.social_users_panel
            id="profile-social-following-panel"
            hidden={true}
            effective_username={@effective_username}
            title="Following"
            users={@following_users}
            empty_text="Not following any profiles yet."
          />
          <.social_users_panel
            id="profile-social-followers-panel"
            hidden={true}
            effective_username={@effective_username}
            title="Followers"
            users={@follower_users}
            empty_text="No profile followers yet."
          />
        </div>
      </.modal>

      <.profile_share name={@effective_username} url={@canonical_url} />
      <div id="profile-home" class="min-h-screen bg-base-300 text-base-content">
        <div class="mx-auto max-w-6xl px-4 py-5 sm:px-6 sm:py-7">
          <header
            id="public-profile-header"
            class="overflow-hidden rounded-2xl border border-line bg-base-100"
          >
            <div class="relative h-24 bg-linear-to-br from-neutral via-primary/20 to-accent/30 sm:h-32">
              <img
                :if={@profile_banner_url}
                src={@profile_banner_url}
                alt=""
                class="absolute inset-0 size-full object-cover"
              />
            </div>
            <div class="px-5 pb-5 sm:px-8 sm:pb-6">
              <div class="relative flex flex-wrap items-end justify-between gap-x-4 gap-y-3">
                <div class="-mt-10 flex min-w-0 flex-1 basis-60 items-end gap-4">
                  <div
                    class="flex size-20 shrink-0 items-center justify-center overflow-hidden rounded-full border-4 border-base-100 bg-base-200 text-3xl font-semibold text-primary sm:size-24"
                    aria-hidden="true"
                  >
                    <img :if={@avatar_url} src={@avatar_url} alt="" class="size-full object-cover" />
                    <span :if={!@avatar_url}>{user_initial(@profile_user)}</span>
                  </div>
                  <h1
                    id="profile-name"
                    class="min-w-0 pt-12 font-serif text-3xl font-semibold tracking-tight wrap-anywhere sm:text-4xl"
                  >
                    {@effective_username}
                  </h1>
                </div>
                <div class="flex flex-wrap items-center gap-2 pt-3">
                  <.link
                    :if={@is_own_profile?}
                    id="profile-settings-link"
                    navigate={~p"/users/settings#user-settings-profile-section"}
                    class="daisy-btn daisy-btn-ghost min-h-10 px-2 text-sm text-muted-content"
                  >
                    <.icon name="hero-pencil-square" class="size-4" /> Edit public profile
                  </.link>
                  <%= if !@is_own_profile? do %>
                    <button
                      :if={@current_user}
                      id="profile-follow-button"
                      type="button"
                      phx-click={
                        if @following_profile?, do: "unfollow_profile", else: "follow_profile"
                      }
                      phx-disable-with="Updating…"
                      title={
                        if @following_profile?,
                          do: "Unfollow #{@effective_username}",
                          else: "Follow #{@effective_username}"
                      }
                      aria-describedby="profile-follow-explanation"
                      class={[
                        "daisy-btn min-h-11",
                        if(@following_profile?,
                          do: "daisy-btn-soft daisy-btn-primary",
                          else: "daisy-btn-primary"
                        )
                      ]}
                    >
                      <.icon
                        name={if @following_profile?, do: "hero-check", else: "hero-plus"}
                        class="size-4"
                      />
                      {if @following_profile?, do: "Following", else: "Follow"}
                      <span :if={@following_profile?} class="sr-only"> · Unfollow {@effective_username}</span>
                    </button>
                    <.link
                      :if={!@current_user}
                      href={~p"/users/log_in?#{%{return_to: @return_path}}"}
                      id="profile-follow-login-link"
                      aria-describedby="profile-follow-explanation"
                      class="daisy-btn daisy-btn-primary min-h-11"
                    ><.icon name="hero-plus" class="size-4" /> Follow</.link>
                  <% end %>
                  <button
                    type="button"
                    id="profile-share-button"
                    phx-click={show_modal("profile-share-modal")}
                    aria-haspopup="dialog"
                    aria-controls="profile-share-modal"
                    class={[
                      "daisy-btn min-h-11",
                      if(@is_own_profile?,
                        do: "daisy-btn-primary",
                        else: "daisy-btn-outline border-line"
                      )
                    ]}
                  >
                    <.icon name="hero-share" class="size-4" /> Share profile
                  </button>
                </div>
              </div>

              <div class="mt-4 flex flex-wrap items-start justify-between gap-x-6 gap-y-3">
                <div class="min-w-0 flex-1 basis-72">
                  <p
                    :if={@profile_user.bio not in [nil, ""]}
                    id="profile-bio"
                    class={[
                      "max-w-2xl text-pretty whitespace-pre-line wrap-anywhere",
                      profile_bio_text_class(@profile_user.bio)
                    ]}
                  >
                    {@profile_user.bio}
                  </p>
                  <div class="mt-1 flex flex-wrap items-center gap-x-4 gap-y-1 text-sm text-muted-content">
                    <a
                      :for={link <- @profile_links}
                      href={link.href}
                      target={if link.kind == "url", do: "_blank"}
                      rel={if link.kind == "url", do: "noopener noreferrer me", else: "me"}
                      class="inline-flex min-h-9 max-w-full items-center gap-1.5 text-primary wrap-anywhere hover:underline focus-visible:outline-primary"
                    >
                      <.icon name={profile_link_icon(link)} class="size-4 shrink-0" />{link.label}
                    </a>
                    <span>Member since {Calendar.strftime(@profile_user.inserted_at, "%B %Y")}</span>
                  </div>
                </div>
                <div class="flex max-w-sm flex-col gap-1 text-sm">
                  <div class="flex flex-wrap items-center gap-x-4">
                    <button
                      id="profile-followers-stat"
                      type="button"
                      phx-click={show_social_modal("followers")}
                      aria-haspopup="dialog"
                      class="min-h-9 rounded hover:text-primary focus-visible:outline-primary"
                    >
                      <strong class="tabular-nums">{length(@follower_users)}</strong> {if length(
                                                                                            @follower_users
                                                                                          ) == 1,
                                                                                          do:
                                                                                            "follower",
                                                                                          else:
                                                                                            "followers"}
                    </button>
                    <button
                      id="profile-following-stat"
                      type="button"
                      phx-click={show_social_modal("following")}
                      aria-haspopup="dialog"
                      class="min-h-9 rounded hover:text-primary focus-visible:outline-primary"
                    >
                      <strong class="tabular-nums">{length(@following_users)}</strong> following
                    </button>
                  </div>
                  <p
                    :if={!@is_own_profile?}
                    id="profile-follow-explanation"
                    class="text-sm leading-5 text-muted-content"
                  >
                    <%= cond do %>
                      <% @following_profile? -> %>
                        See updates from these public grids in <.link
                          navigate={~p"/activity"}
                          class="text-primary underline"
                        >Activity</.link>.
                      <% @current_user -> %>
                        Follow to see updates from these public grids in Activity.
                      <% true -> %>
                        Sign in to follow and see public updates in Activity.
                    <% end %>
                  </p>
                </div>
              </div>
            </div>
          </header>

          <section
            :if={@grid_count > 0}
            id="profile-browse"
            aria-label="Explore public grids"
            class="mt-6 flex flex-wrap items-center justify-between gap-3"
          >
            <nav
              aria-label="Topics"
              id="profile-topics"
              class="flex min-w-0 flex-1 basis-[36rem] flex-wrap gap-2"
            >
              <.link
                id="profile-all-topics"
                patch={topic_path(@profile_path, @filters, "")}
                aria-current={if @topic == "", do: "page"}
                class="inline-flex min-h-9 items-center rounded-full border border-line bg-base-100 px-3 text-sm hover:text-primary aria-[current]:border-primary aria-[current]:bg-primary/10 aria-[current]:text-primary"
              >
                All topics
              </.link>
              <.link
                :for={{tag, count} <- @topics}
                id={"profile-topic-" <> Base.url_encode64(tag, padding: false)}
                patch={topic_path(@profile_path, @filters, tag)}
                aria-current={if @topic == tag, do: "page"}
                class="inline-flex min-h-9 max-w-full items-center gap-2 rounded-full border border-line bg-base-100 px-3 text-sm wrap-anywhere hover:text-primary aria-[current]:border-primary aria-[current]:bg-primary/10 aria-[current]:text-primary"
              >
                {tag_label(tag)} <span class="text-xs tabular-nums">{count}</span>
              </.link>
            </nav>
            <.form
              for={@search_form}
              id="profile-search"
              role="search"
              phx-change="search"
              phx-submit="search"
              class="relative w-full sm:w-64"
            >
              <.icon
                name="hero-magnifying-glass"
                class="pointer-events-none absolute start-3 top-1/2 z-10 size-4 -translate-y-1/2 text-muted-content"
              />
              <.input
                field={@search_form[:q]}
                id="profile-search-input"
                type="search"
                phx-debounce="300"
                maxlength="120"
                autocomplete="off"
                aria-label={"Search #{@effective_username}’s public grids"}
                placeholder="Search titles and topics"
                class="daisy-input min-h-11 w-full bg-base-100 ps-9 text-base sm:text-sm"
              />
            </.form>
          </section>

          <section
            :if={@featured_count > 0}
            id="profile-start-here"
            aria-labelledby="profile-featured-heading"
            class="mt-7"
          >
            <div class="mb-4 flex flex-wrap items-baseline justify-between gap-2">
              <h2
                id="profile-featured-heading"
                class="font-serif text-3xl font-semibold tracking-tight"
              >
                Start here
              </h2>
              <p id="profile-featured-description" class="text-sm text-muted-content">
                <%= cond do %>
                  <% @is_own_profile? && @pin_count == 0 -> %>
                    Suggested picks. Pin up to {@pin_limit} public grids to choose what visitors see first.
                  <% @is_own_profile? -> %>
                    {@pin_count} of {@pin_limit} pinned. {if @grid_count > @pin_limit,
                      do: "Unpin all to return to suggested picks."}
                  <% @pin_count > 0 -> %>
                    Selected by {@effective_username}
                  <% true -> %>
                    Suggested conversations
                <% end %>
              </p>
            </div>
            <div
              id="profile-featured-grid-list"
              phx-update="stream"
              class={[
                "grid gap-4",
                @featured_count == 3 && "lg:grid-cols-3",
                @featured_count == 2 && "md:grid-cols-2"
              ]}
            >
              <.featured_card
                :for={{id, item} <- @streams.featured_grids}
                id={id}
                graph={item.graph}
                owner?={@is_own_profile?}
                preview={item.preview}
                return_path={@return_path}
              />
            </div>
          </section>

          <section id="public-grids-content" aria-labelledby="profile-grids-heading" class="mt-8">
            <div class="mb-4 flex flex-wrap items-baseline justify-between gap-2">
              <h2 id="profile-grids-heading" class="font-serif text-3xl font-semibold tracking-tight">
                Public grids
              </h2>
              <p
                id="profile-result-count"
                role="status"
                class="text-sm text-muted-content wrap-anywhere"
              >
                <%= if @topic != "" || @search != "" do %>
                  {@result_count} {if @result_count == 1, do: "result", else: "results"}{if @topic !=
                                                                                              "",
                                                                                            do:
                                                                                              " in #{tag_label(@topic)}"}{if @search !=
                                                                                                                               "",
                                                                                                                             do:
                                                                                                                               " for “#{@search}”"}
                  <.link
                    id="profile-clear"
                    patch={@profile_path}
                    class="ms-2 font-medium text-primary hover:underline"
                  >Clear filters</.link>
                <% else %>
                  {@grid_count} {if @grid_count == 1, do: "grid", else: "grids"} · {profile_idea_count_label(
                    @idea_count
                  )}
                <% end %>
              </p>
            </div>
            <p
              :if={@is_own_profile? && @result_count > 0 && @featured_count == 0}
              id="profile-pin-hint"
              class="mb-4 text-sm text-muted-content"
            >
              <%= if @pin_count == 0 do %>
                Pin up to {@pin_limit} grids to feature them at the top of your profile.
              <% else %>
                {@pin_count} of {@pin_limit} pinned.
                <.link
                  patch={@profile_path <> "#profile-start-here"}
                  class="font-medium text-primary hover:underline"
                >View Start here</.link>
              <% end %>
            </p>
            <div
              :if={@grid_count == 0}
              id="profile-empty"
              class="rounded-xl border border-line bg-base-100 px-5 py-9 text-center"
            >
              <h3 class="font-serif text-xl font-semibold">No public grids yet.</h3>
              <p class="mt-2 text-sm text-muted-content">
                <%= if @is_own_profile? do %>
                  Choose a grid in
                  <.link navigate={~p"/my/learning"} class="text-primary underline">My Learning</.link>
                  and make it public when you’re ready to share it.
                <% else %>
                  Browse
                  <.link navigate={~p"/community"} class="text-primary underline">Community</.link>
                  for more questions to explore.
                <% end %>
              </p>
            </div>
            <div
              :if={@grid_count > 0 && @result_count == 0}
              id="profile-no-results"
              class="rounded-xl border border-line bg-base-100 p-8 text-center text-sm"
            >
              No matching grids. Try another title or topic.
            </div>
            <div
              id="profile-public-grid-list"
              phx-update="stream"
              class="divide-y divide-line overflow-hidden rounded-xl border border-line bg-base-100 empty:hidden"
            >
              <.public_grid_row
                :for={{id, graph} <- @streams.public_grids}
                id={id}
                graph={graph}
                owner?={@is_own_profile?}
                return_path={@return_path}
                profile_path={@profile_path}
                filters={@filters}
              />
            </div>
            <nav
              :if={@pages > 1}
              aria-label="Public grid pages"
              id="profile-pages"
              class="mt-4 flex items-center justify-center gap-4 text-sm"
            >
              <.link
                :if={@page > 1}
                id="profile-prev"
                patch={browse_path(@profile_path, %{@filters | "page" => @page - 1}) <> "#public-grids-content"}
                class="daisy-btn daisy-btn-ghost min-h-11"
              >
                <.icon name="hero-chevron-left" class="size-4" /> Previous
              </.link>
              <span>Page {@page} of {@pages}</span>
              <.link
                :if={@page < @pages}
                id="profile-next"
                patch={browse_path(@profile_path, %{@filters | "page" => @page + 1}) <> "#public-grids-content"}
                class="daisy-btn daisy-btn-ghost min-h-11"
              >
                Next <.icon name="hero-chevron-right" class="size-4" />
              </.link>
            </nav>
          </section>
          <.link
            id="profile-community"
            navigate={~p"/community"}
            class="mt-5 inline-flex min-h-11 items-center gap-2 text-sm font-semibold text-primary hover:underline"
          >
            Explore Community <.icon name="hero-arrow-right" class="size-4" />
          </.link>
        </div>
      </div>
    </Layouts.app>
    """
  end

  defp profile_idea_count_label(1), do: "1 idea"
  defp profile_idea_count_label(count), do: "#{count} ideas"

  defp profile_grid_title(graph) do
    title = Map.get(graph, :title) || "Untitled grid"

    case String.next_grapheme(title) do
      {first, rest} -> String.upcase(first) <> rest
      nil -> "Untitled grid"
    end
  end

  defp profile_bio_size(bio) when is_binary(bio) do
    bio
    |> String.trim()
    |> String.length()
    |> profile_bio_size()
  end

  defp profile_bio_size(length) when length <= 80, do: "short"
  defp profile_bio_size(length) when length <= 160, do: "medium"
  defp profile_bio_size(_length), do: "long"

  defp profile_bio_text_class(bio) when is_binary(bio),
    do: bio |> profile_bio_size() |> profile_bio_size_text_class()

  defp profile_bio_size_text_class("short"),
    do: "text-2xl leading-8"

  defp profile_bio_size_text_class("medium"),
    do: "text-xl leading-7"

  defp profile_bio_size_text_class("long"), do: "text-lg leading-7"
end
