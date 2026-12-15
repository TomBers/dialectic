defmodule DialecticWeb.CommunityLive do
  use DialecticWeb, :live_view

  alias Dialectic.DbActions.Graphs

  on_mount {DialecticWeb.UserAuth, :mount_current_user}

  @limit 12
  @topic_limit 50
  @tag_generation_timeout_ms :timer.minutes(6)

  @impl true
  def mount(_params, _session, socket) do
    if connected?(socket), do: Phoenix.PubSub.subscribe(Dialectic.PubSub, "graphs")

    socket =
      socket
      |> assign(
        page_title: "Community Grids",
        page_description:
          "Discover questions, follow different perspectives and build on ideas shared by the RationalGrid community.",
        search_term: "",
        active_tag: nil,
        active_category: nil,
        active_size: "all",
        total_count: 0,
        page: 1,
        page_count: 1,
        sort: "newest",
        browse_params: %{},
        topic_filter: "",
        topic_form: to_form(%{"topic_filter" => ""}),
        generating_tags: MapSet.new(),
        tag_generation_jobs: %{},
        search_form: to_form(%{"search" => ""})
      )
      |> stream_configure(:topics,
        dom_id: fn topic -> "community-topic-" <> Base.url_encode64(topic.id, padding: false) end
      )
      |> stream(:topics, [])
      |> stream_configure(:graphs,
        dom_id: fn item -> graph_dom_id(item.graph, "community-grid") end
      )
      |> stream(:graphs, [])
      |> stream_configure(:spotlight,
        dom_id: fn item -> graph_dom_id(item.graph, "community-grid") end
      )
      |> stream(:spotlight, [])
      |> stream_configure(:voices,
        dom_id: fn item -> graph_dom_id(item.graph, "community-grid") end
      )
      |> stream(:voices, [])
      |> stream_configure(:popular,
        dom_id: fn item -> "popular-topic-" <> Base.url_encode64(item.id, padding: false) end
      )
      |> stream(:popular, [])
      |> stream(:creators, [])

    {:ok, socket, layout: false}
  end

  @impl true
  def handle_params(params, _url, socket) do
    search = Dialectic.Search.normalize_query(params["search"] || "")
    tag = resolve_tag(params["tag"])

    category_param =
      case params["category"] do
        "partners" -> "all"
        category when category in ["curated", "all", "discover", "active"] -> category
        _ -> nil
      end

    legacy_size = %{"seedlings" => "small", "deep_dives" => "large"}[params["category"]]
    size = normalize_size(params["size"] || legacy_size)

    category =
      category_param ||
        if(
          search != "" or tag != nil or size != "all" or params["sort"] in ["updated", "largest"],
          do: "all",
          else: "discover"
        )

    sort = if params["sort"] in ["updated", "largest"], do: params["sort"], else: "newest"

    browse_params =
      clean_params(%{
        "search" => search,
        "tag" => if(tag, do: Graphs.normalize_tag(tag)),
        "category" => category_param,
        "size" => size,
        "sort" => if(sort != "newest", do: sort)
      })

    {:noreply,
     socket
     |> assign(
       search_term: search,
       active_tag: tag,
       active_category: category,
       active_size: size,
       sort: sort,
       page: parse_page(params["page"]),
       browse_params: browse_params,
       topic_filter: "",
       topic_form: to_form(%{"topic_filter" => ""}),
       search_form: to_form(%{"search" => search})
     )
     |> load_results()
     |> stream_topics()}
  end

  @impl true
  def handle_event("surprise", _, socket) do
    case Dialectic.Community.surprise() do
      nil ->
        {:noreply,
         put_flash(socket, :info, "No conversations with follow-ups are available yet.")}

      graph ->
        {:noreply,
         push_navigate(socket, to: graph_path(graph, nil, socket.assigns.grid_nav_params))}
    end
  end

  def handle_event("search", %{"search" => term}, socket) do
    {:noreply,
     push_patch(socket,
       to:
         browse_path(socket.assigns.browse_params, %{
           "search" => Dialectic.Search.normalize_query(term)
         })
     )}
  end

  def handle_event("filter_topics", %{"topic_filter" => term}, socket) do
    term = trimmed_string(term)

    {:noreply,
     socket
     |> assign(topic_filter: term, topic_form: to_form(%{"topic_filter" => term}))
     |> stream_topics()}
  end

  def handle_event("load_more_topics", _params, socket) do
    if socket.assigns.more_topics? do
      {:noreply, stream_topics(socket, reset: false)}
    else
      {:noreply, socket}
    end
  end

  def handle_event("generate_tags", %{"identifier" => identifier}, socket) do
    if admin?(socket.assigns.current_user) do
      graph = Graphs.get_graph_by_slug_or_title(identifier)

      cond do
        is_nil(graph) ->
          {:noreply, put_flash(socket, :error, "Grid not found")}

        tagged?(graph) ->
          {:noreply, socket}

        true ->
          auto_tagger =
            Application.get_env(
              :dialectic,
              :auto_tagger_module,
              Dialectic.Categorisation.AutoTagger
            )

          case auto_tagger.tag_graph(graph) do
            :ok ->
              {:noreply, mark_tags_generating(socket, graph.title, nil)}

            {:ok, pid} ->
              {:noreply, mark_tags_generating(socket, graph.title, pid)}

            _error ->
              {:noreply, put_flash(socket, :error, "Could not start tag generation")}
          end
      end
    else
      {:noreply, put_flash(socket, :error, "Only admins can generate tags")}
    end
  end

  @impl true
  def handle_info({:tags_updated, title, tags}, socket) do
    {:noreply,
     socket
     |> clear_tag_generation(title)
     |> load_results(%{title => tags})
     |> stream_topics()}
  end

  def handle_info({:DOWN, monitor_ref, :process, _pid, reason}, socket) do
    case job_for_monitor(socket.assigns.tag_generation_jobs, monitor_ref) do
      nil ->
        {:noreply, socket}

      {title, _job} when reason == :normal ->
        jobs = put_in(socket.assigns.tag_generation_jobs[title].monitor_ref, nil)
        {:noreply, assign(socket, :tag_generation_jobs, jobs)}

      {title, _job} ->
        {:noreply,
         socket
         |> clear_tag_generation(title)
         |> load_results()
         |> put_flash(:error, "Tag generation stopped unexpectedly")}
    end
  end

  def handle_info({:tag_generation_timeout, title}, socket) do
    if MapSet.member?(socket.assigns.generating_tags, title) do
      {:noreply,
       socket
       |> clear_tag_generation(title)
       |> load_results()
       |> put_flash(:error, "Tag generation timed out. Please try again.")}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div class="min-h-screen bg-base-300 text-base-content">
        <div class="mx-auto w-full max-w-6xl px-4 pb-12 pt-7 sm:px-7 sm:pt-10">
          <header
            id="community-page-header"
            class="flex flex-wrap items-center justify-between gap-x-6 gap-y-5"
          >
            <div class="min-w-0">
              <h1
                id="community-page-title"
                class="font-serif text-3xl font-semibold leading-tight tracking-tight wrap-anywhere sm:text-4xl lg:text-[2.65rem]"
              >
                {if @active_tag,
                  do: "#{tag_label(@active_tag)} grids",
                  else: "What are people thinking about?"}
              </h1>
              <p :if={is_nil(@active_tag)} class="mt-2 text-base text-muted-content">
                Find a question that intrigues you. See where others took it, or add your own perspective.
              </p>
              <p
                :if={@active_tag}
                id="community-topic-description"
                class="mt-2 text-sm text-muted-content"
              >
                {@page_description}
              </p>
            </div>
            <button
              id="community-surprise"
              type="button"
              phx-click="surprise"
              phx-disable-with="Finding a conversation…"
              title="Open a random public conversation with follow-ups"
              class="inline-flex min-h-11 items-center gap-2 rounded-full border border-primary/40 bg-primary/5 px-4 text-sm font-semibold text-primary hover:bg-primary/15 focus-visible:outline-primary"
            >
              <.icon name="hero-arrows-right-left" class="size-4" /> Surprise me
            </button>
          </header>
          <div id="community-browser" class="mt-6">
            <section id="community-search" aria-label="Community grid results" class="min-w-0">
              <div id="community-results-heading" tabindex="-1" class="scroll-mt-14 outline-hidden">
                <div class="flex flex-wrap items-center justify-between gap-x-6 gap-y-3 border-b border-line">
                  <nav
                    id="community-format-filters"
                    aria-label="Grid collections"
                    class="flex flex-wrap items-center gap-x-4 sm:gap-x-7"
                  >
                    <.link
                      :for={
                        {category, label} <- [
                          {"discover", "Discover"},
                          {"all", "Latest"},
                          {"active", "Active discussions"}
                        ]
                      }
                      id={"community-format-#{category}"}
                      patch={collection_path(@browse_params, category)}
                      aria-current={if @active_category == category, do: "page"}
                      class="inline-flex min-h-12 items-center border-b-2 border-transparent text-sm font-semibold text-muted-content hover:text-base-content focus-visible:outline-primary aria-[current=page]:border-primary aria-[current=page]:text-primary sm:min-h-14 sm:text-base"
                    >
                      {label}
                    </.link>
                  </nav>
                  <.form
                    for={@search_form}
                    id="community-search-form"
                    role="search"
                    aria-label="Search community grids"
                    phx-change="search"
                    phx-submit="search"
                    class="relative mb-2 w-full min-w-0 sm:max-w-xs"
                  >
                    <.icon
                      name="hero-magnifying-glass"
                      class="pointer-events-none absolute top-1/2 left-3 z-10 size-4 -translate-y-1/2 text-muted-content"
                    />
                    <.input
                      id="community-search-input"
                      field={@search_form[:search]}
                      type="search"
                      aria-label={search_scope(@browse_params["category"], @active_tag)}
                      placeholder="Search questions, ideas or sources"
                      phx-debounce="300"
                      class="daisy-input min-h-11 w-full pl-9 text-base placeholder:text-muted-content sm:text-sm"
                      autocomplete="off"
                    />
                  </.form>
                </div>
                <div class="mt-4 flex flex-wrap items-center justify-between gap-x-4 gap-y-1">
                  <h2 class="min-w-0 font-serif text-xl font-semibold wrap-anywhere sm:text-2xl">
                    {results_heading(@search_term, @active_tag, @active_category, @active_size, @sort)}
                  </h2>
                  <div class="flex flex-wrap items-center gap-4">
                    <.link
                      :if={@active_category in ["discover", "curated"]}
                      id="community-format-curated"
                      aria-current={if @active_category == "curated", do: "page"}
                      patch={browse_path(@browse_params, %{"category" => "curated"})}
                      class="inline-flex min-h-10 items-center gap-1.5 text-sm font-medium text-primary hover:underline"
                    >
                      <.icon name="hero-bookmark" class="size-4" /> Editor’s picks
                    </.link>
                    <p
                      id="community-result-count"
                      role="status"
                      class="text-sm text-muted-content tabular-nums"
                    >
                      {result_count_label(@total_count, @page, @page_size)}
                    </p>
                  </div>
                </div>
                <p :if={@active_category == "active"} class="mt-1 text-sm text-muted-content">
                  Ordered by the latest question or thought added to each conversation.
                </p>
              </div>
              <div
                :if={@active_tag || @search_term != "" || @active_size != "all"}
                id="community-active-filters"
                class="mb-2 flex flex-wrap items-center gap-2 text-xs"
              >
                <.link
                  :if={@active_tag}
                  id="community-clear-topic"
                  patch={browse_path(@browse_params, %{"tag" => nil})}
                  class="daisy-badge daisy-badge-soft daisy-badge-primary min-h-6 gap-1 font-medium"
                >{tag_label(@active_tag)}<.icon name="hero-x-mark" class="h-3.5 w-3.5" /><span class="sr-only">Remove topic filter</span></.link>
                <.link
                  :if={@active_size != "all"}
                  id="community-clear-size"
                  patch={browse_path(@browse_params, %{"size" => nil})}
                  class="daisy-badge daisy-badge-soft daisy-badge-primary min-h-6 gap-1 font-medium"
                >{String.capitalize(@active_size)} grids<.icon name="hero-x-mark" class="h-3.5 w-3.5" /><span class="sr-only">Remove size filter</span></.link>
                <.link
                  id="community-clear-filters"
                  patch={browse_path(@browse_params, %{"tag" => nil, "search" => nil, "size" => nil})}
                  class="px-1 py-1.5 font-medium text-muted-content underline underline-offset-2 hover:text-primary"
                >Clear filters</.link>
              </div>
              <div
                :if={@total_count == 0}
                id="community-empty-results"
                class="rounded-lg border border-line bg-base-100 px-6 py-8 text-center"
              >
                <p class="font-semibold text-base-content">
                  {if @active_category == "active",
                    do: "No discussions with recorded activity here yet",
                    else: "No matching grids"}
                </p>
                <p class="mt-1 text-sm text-muted-content">Try a different search or topic.</p>
                <.link
                  :if={@active_category != "all"}
                  id="community-empty-reset"
                  patch={browse_path(@browse_params, %{"category" => "all"})}
                  class="mt-4 inline-flex text-sm font-semibold text-primary underline underline-offset-4"
                >Search all grids</.link>
              </div>
              <.cards
                id="community-spotlight"
                items={@streams.spotlight}
                style={:spotlight}
                visible={@spotlight?}
                active_tag={@active_tag}
                browse_params={@browse_params}
                grid_nav_params={@grid_nav_params}
                current_user={@current_user}
                generating_tags={@generating_tags}
              />
              <section
                id="community-topic-browser"
                aria-label="Explore a topic"
                class="my-5 border-y border-line py-3"
              >
                <div class="flex flex-wrap items-center gap-x-5 gap-y-2">
                  <h2 class="text-sm font-semibold">Explore a topic</h2>
                  <div
                    id="community-popular-topics"
                    phx-update="stream"
                    class="flex min-w-0 flex-wrap gap-2"
                  >
                    <.link
                      :for={{id, topic} <- @streams.popular}
                      id={id}
                      patch={browse_path(@browse_params, %{"tag" => topic.id})}
                      aria-current={if @active_tag == topic.tag, do: "page"}
                      class="inline-flex min-h-9 max-w-full items-center gap-2 rounded-full border border-line bg-base-100 px-3 text-sm font-medium wrap-anywhere hover:border-primary/60 hover:text-primary aria-[current=page]:border-primary aria-[current=page]:text-primary"
                    >
                      {tag_label(topic.tag)}
                      <span class="text-xs text-muted-content tabular-nums">{topic.count}</span>
                    </.link>
                  </div>
                </div>
                <details
                  id="community-topic-panel"
                  phx-mounted={JS.ignore_attributes("open")}
                  class="group min-w-0"
                >
                  <summary class="inline-flex min-h-10 cursor-pointer list-none items-center gap-2 rounded-md text-sm font-semibold text-primary focus-visible:outline-primary [&::-webkit-details-marker]:hidden">
                    <span class="flex items-center gap-2">
                      Browse all topics
                    </span>
                    <.icon
                      name="hero-chevron-down"
                      class="h-4 w-4 text-muted-content transition group-open:rotate-180"
                    />
                  </summary>
                  <div class="mt-1 rounded-xl border border-line bg-base-100 p-4">
                    <.form
                      for={@topic_form}
                      id="community-topic-search-form"
                      phx-change="filter_topics"
                      phx-submit="filter_topics"
                    >
                      <.input
                        id="community-topic-search-input"
                        field={@topic_form[:topic_filter]}
                        type="search"
                        aria-label="Find a topic"
                        placeholder="Find a topic…"
                        phx-debounce="150"
                        autocomplete="off"
                        class="daisy-input daisy-input-sm w-full bg-base-200 text-base placeholder:text-muted-content lg:text-sm"
                      />
                    </.form>
                    <.link
                      id="community-all-topics"
                      phx-click={close_topics()}
                      patch={browse_path(@browse_params, %{"tag" => nil})}
                      aria-current={if is_nil(@active_tag), do: "page"}
                      class={[
                        "mt-2 flex items-center justify-between rounded-md px-2 py-1.5 text-sm font-semibold",
                        if(is_nil(@active_tag),
                          do: "bg-primary/12 text-primary",
                          else: "text-muted-content hover:bg-base-200"
                        )
                      ]}
                    >All topics <.icon name="hero-squares-2x2" class="h-4 w-4" /></.link>
                    <div
                      id="community-topics"
                      phx-update="stream"
                      class="mt-1 grid max-h-80 grid-cols-2 gap-1 overflow-y-auto sm:grid-cols-3 lg:grid-cols-5"
                    >
                      <%= for {id, topic} <- @streams.topics do %>
                        <.link
                          id={id}
                          phx-click={close_topics()}
                          patch={browse_path(@browse_params, %{"tag" => topic.id})}
                          aria-current={if @active_tag == topic.tag, do: "page"}
                          class={[
                            "flex min-w-0 items-center wrap-anywhere rounded-md px-2 py-1.5 text-sm",
                            if(@active_tag == topic.tag,
                              do: "bg-primary/12 font-semibold text-primary",
                              else: "text-muted-content hover:bg-base-200 hover:text-primary"
                            )
                          ]}
                        >{tag_label(topic.tag)}</.link>
                      <% end %>
                    </div>
                    <button
                      :if={@more_topics?}
                      id="community-more-topics"
                      type="button"
                      phx-click="load_more_topics"
                      phx-disable-with="Loading…"
                      aria-controls="community-topics"
                      class="daisy-btn daisy-btn-ghost daisy-btn-sm mt-2 w-full text-primary hover:bg-primary/12"
                    >
                      Show more topics
                    </button>
                    <p
                      :if={@visible_topic_count == 0}
                      id="community-no-topics"
                      class="px-3 py-4 text-sm text-muted-content"
                    >
                      No matching topics. Try a broader term.
                    </p>
                  </div>
                </details>
              </section>
              <h2 :if={@voices?} class="mb-3 font-serif text-xl font-semibold sm:text-2xl">
                From the community
              </h2>
              <.cards
                id="community-voices"
                items={@streams.voices}
                style={:voice}
                visible={@voices?}
                active_tag={@active_tag}
                browse_params={@browse_params}
                grid_nav_params={@grid_nav_params}
                current_user={@current_user}
                generating_tags={@generating_tags}
              />
              <h2
                :if={@spotlight? && @more?}
                class="mb-3 mt-7 font-serif text-xl font-semibold sm:text-2xl"
              >
                More to explore
              </h2>
              <.cards
                id="community-grid-list"
                items={@streams.graphs}
                style={if(@active_category == "active", do: :active, else: :list)}
                visible={@more?}
                active_tag={@active_tag}
                browse_params={@browse_params}
                grid_nav_params={@grid_nav_params}
                current_user={@current_user}
                generating_tags={@generating_tags}
              />
              <.result_pagination
                :if={@page_count > 1}
                id="community"
                page={@page}
                page_count={@page_count}
                params={@browse_params}
                class="mt-4"
              />
              <section
                :if={@has_creators?}
                id="community-people"
                aria-labelledby="community-people-heading"
                class="mt-6 border-t border-line pt-4"
              >
                <h2 id="community-people-heading" class="text-sm font-semibold">
                  Creators in {tag_label(@active_tag)}
                </h2>
                <div
                  id="community-creators"
                  phx-update="stream"
                  class="mt-3 grid gap-3 sm:grid-cols-2"
                >
                  <.link
                    :for={{id, creator} <- @streams.creators}
                    id={id}
                    navigate={~p"/u/#{creator.username}"}
                    class="flex items-center gap-2 text-sm text-base-content hover:text-primary"
                  >
                    <img
                      :if={creator.avatar_url && creator.avatar_url != ""}
                      src={creator.avatar_url}
                      alt=""
                      class="h-8 w-8 shrink-0 rounded-full object-cover"
                    />
                    <.icon
                      :if={!creator.avatar_url || creator.avatar_url == ""}
                      name="hero-user-circle"
                      class="h-8 w-8 shrink-0 text-muted-content"
                    />
                    <span class="min-w-0">
                      <span class="block truncate font-semibold">{creator.username}</span>
                      <span class="block text-xs text-muted-content">{creator.grid_count} public {if creator.grid_count ==
                                                                                                       1,
                                                                                                     do:
                                                                                                       "grid",
                                                                                                     else:
                                                                                                       "grids"}</span>
                    </span>
                  </.link>
                </div>
              </section>
              <div
                id="community-contribute"
                class="mt-8 flex flex-wrap items-center justify-between gap-4 rounded-2xl border border-line bg-base-100 p-6"
              >
                <div>
                  <h2 class="font-serif text-2xl font-semibold">What’s on your mind?</h2>
                  <p class="mt-1 text-sm text-muted-content">
                    Start with a question and see where the conversation takes you.
                  </p>
                </div>
                <.link
                  id="community-contribute-create-grid"
                  href={start_grid_path(@current_user)}
                  navigate={if @current_user, do: start_grid_path(@current_user)}
                  class="daisy-btn daisy-btn-primary min-h-11"
                >Ask a question<.icon name="hero-arrow-right" class="h-4 w-4" /></.link>
              </div>
            </section>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end

  attr :id, :string, required: true
  attr :page, :integer, required: true
  attr :page_count, :integer, required: true
  attr :params, :map, required: true
  attr :class, :string, default: nil

  defp result_pagination(assigns) do
    assigns =
      assign(assigns,
        desktop_pages: pagination_pages(assigns.page, assigns.page_count, 10),
        mobile_pages: pagination_pages(assigns.page, assigns.page_count, 5)
      )

    ~H"""
    <nav
      id={@id <> "-pagination"}
      aria-label="Grid result pages"
      class={@class}
    >
      <div class="overflow-x-auto py-1">
        <div class="flex w-max min-w-full items-center justify-between gap-2 px-1">
          <div class="shrink-0">
            <button
              :if={@page == 1}
              id={@id <> "-previous-page"}
              type="button"
              disabled
              aria-label="Previous page"
              class="daisy-btn daisy-btn-outline h-auto inline-flex min-h-11 cursor-default items-center gap-1.5 rounded-md border border-line bg-base-200 px-3 text-sm font-medium text-muted-content"
            ><.icon name="hero-arrow-left" class="h-4 w-4" />Previous</button>
            <.link
              :if={@page > 1}
              id={@id <> "-previous-page"}
              patch={result_page_path(@params, @page - 1)}
              rel="prev"
              aria-label="Previous page"
              class="inline-flex min-h-11 items-center gap-1.5 rounded-md border border-line bg-base-100 px-3 text-sm font-medium text-base-content hover:border-primary focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
            ><.icon name="hero-arrow-left" class="h-4 w-4" />Previous</.link>
          </div>
          <.pagination_numbers
            id={@id}
            pages={@desktop_pages}
            page={@page}
            params={@params}
            class="hidden sm:flex"
          />
          <.pagination_numbers
            id={@id <> "-mobile"}
            pages={@mobile_pages}
            page={@page}
            params={@params}
            class="flex sm:hidden"
          />
          <div class="shrink-0">
            <button
              :if={@page == @page_count}
              id={@id <> "-next-page"}
              type="button"
              disabled
              aria-label="Next page"
              class="daisy-btn daisy-btn-outline h-auto inline-flex min-h-11 cursor-default items-center gap-1.5 rounded-md border border-line bg-base-200 px-3 text-sm font-medium text-muted-content"
            >Next<.icon name="hero-arrow-right" class="h-4 w-4" /></button>
            <.link
              :if={@page < @page_count}
              id={@id <> "-next-page"}
              patch={result_page_path(@params, @page + 1)}
              rel="next"
              aria-label="Next page"
              class="inline-flex min-h-11 items-center gap-1.5 rounded-md border border-line bg-base-100 px-3 text-sm font-medium text-base-content hover:border-primary focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
            >Next<.icon name="hero-arrow-right" class="h-4 w-4" /></.link>
          </div>
        </div>
      </div>
      <span
        id={@id <> "-page-number"}
        class="mt-1 block text-center text-xs tabular-nums text-muted-content"
      >
        Page {@page} of {@page_count}
      </span>
    </nav>
    """
  end

  attr :id, :string, required: true
  attr :pages, :list, required: true
  attr :page, :integer, required: true
  attr :params, :map, required: true
  attr :class, :string, required: true

  defp pagination_numbers(assigns) do
    ~H"""
    <div class={[
      "grow shrink-0 flex-nowrap items-center gap-1",
      if(length(@pages) <= 5, do: "justify-center", else: "justify-between"),
      @class
    ]}>
      <%= for {item, index} <- Enum.with_index(@pages) do %>
        <%= if item == :ellipsis do %>
          <span
            id={@id <> "-gap-#{index}"}
            aria-hidden="true"
            class="w-4 shrink-0 text-center text-muted-content"
          >…</span>
        <% else %>
          <.link
            id={@id <> "-page-#{item}"}
            patch={result_page_path(@params, item)}
            aria-label={"Page #{item}"}
            aria-current={if(item == @page, do: "page")}
            class={[
              "inline-flex min-h-11 min-w-10 items-center justify-center rounded-md px-2 text-sm tabular-nums transition focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary",
              if(item == @page,
                do: "bg-primary font-semibold text-primary-content shadow-sm",
                else: "font-medium text-base-content hover:bg-primary/12 hover:text-primary"
              )
            ]}
          >{item}</.link>
        <% end %>
      <% end %>
    </div>
    """
  end

  defp result_page_path(params, page) do
    browse_path(params, %{"page" => page}) <> "#community-results-heading"
  end

  defp pagination_pages(page, page_count, window_size) do
    first = max(1, min(page - div(window_size - 1, 2), page_count - window_size + 1))
    nearby = first..min(first + window_size - 1, page_count)

    [1, page_count | Enum.to_list(nearby)]
    |> Enum.uniq()
    |> Enum.sort()
    |> Enum.chunk_every(2, 1, :discard)
    |> Enum.flat_map(fn [left, right] ->
      cond do
        right - left == 1 -> [left]
        right - left == 2 -> [left, left + 1]
        true -> [left, :ellipsis]
      end
    end)
    |> Kernel.++([page_count])
  end

  defp cards(assigns) do
    ~H"""
    <div
      id={@id}
      phx-update="stream"
      hidden={!@visible}
      class={["community-cards", @browse_params["search"] && "community-matches"]}
    >
      <.community_grid_row
        :for={{id, item} <- @items}
        id={id}
        graph={item.graph}
        author_name={item.author_name}
        author_avatar_url={item.author_avatar_url}
        preview={item.preview}
        people={item.people}
        style={@style}
        matches={Map.get(item, :matches, [])}
        selected_tag={@active_tag}
        browse_params={@browse_params}
        grid_nav_params={@grid_nav_params}
        can_join={!is_nil(@current_user) && !item.graph.locked}
        can_generate_tags={admin?(@current_user)}
        generating_tags={@generating_tags}
      />
    </div>
    """
  end

  defp preview_label(%{kind: "thesis"}), do: "AI argument in favour"
  defp preview_label(%{kind: "antithesis"}), do: "AI counterargument"
  defp preview_label(%{kind: "synthesis"}), do: "AI synthesis"
  defp preview_label(%{kind: kind}) when kind in ["answer", "explain"], do: "AI response"

  defp preview_label(preview) do
    kind = if preview.kind == "question", do: "Question", else: "Thought"
    if preview.username in [nil, ""], do: kind, else: kind <> " from @" <> preview.username
  end

  defp preview_icon("question"), do: "hero-question-mark-circle"
  defp preview_icon("user"), do: "hero-chat-bubble-left"
  defp preview_icon(_), do: "hero-sparkles"

  defp activity_label(graph) do
    action =
      if graph.activity_action == Dialectic.GridActivity.Actions.node_comment_created(),
        do: "Thought",
        else: "Question"

    days = Date.diff(Date.utc_today(), DateTime.to_date(graph.activity_at))

    date =
      case days do
        0 -> "today"
        1 -> "yesterday"
        _ -> Calendar.strftime(graph.activity_at, "on %d %b %Y")
      end

    "#{action} added #{date}"
  end

  attr :can_join, :boolean, required: true
  attr :style, :atom, required: true
  attr :preview, :any, required: true
  attr :people, :list, required: true
  attr :id, :string, required: true
  attr :graph, :map, required: true
  attr :author_name, :string, default: nil
  attr :author_avatar_url, :string, default: nil
  attr :matches, :list, default: []
  attr :selected_tag, :string, default: nil
  attr :browse_params, :map, required: true
  attr :grid_nav_params, :list, required: true
  attr :can_generate_tags, :boolean, default: false
  attr :generating_tags, :any, required: true

  defp community_grid_row(assigns) do
    tags = visible_tags(assigns.graph, assigns.selected_tag) |> Enum.take(2)

    assigns =
      assigns
      |> assign(:title, display_title(assigns.graph))
      |> assign(:tags, tags)
      |> assign(:node_count, assigns.graph.node_count)
      |> assign(:generating_tags?, MapSet.member?(assigns.generating_tags, assigns.graph.title))

    ~H"""
    <article
      id={@id}
      data-role="community-grid-row"
      data-card={@style}
      class="community-card"
    >
      <div
        :if={@style == :active || @graph.curated}
        class="mb-2 flex flex-wrap items-center gap-3 text-xs font-medium text-primary"
      >
        <.link
          :if={@style == :active}
          id={@id <> "-activity"}
          navigate={graph_path(@graph, @graph.activity_id, @grid_nav_params)}
          class="inline-flex items-center gap-1.5 hover:underline"
        >
          <.icon name="hero-clock" class="size-4" />
          <time datetime={DateTime.to_iso8601(@graph.activity_at)}>{activity_label(@graph)}</time>
        </.link>
        <span :if={@graph.curated} class="inline-flex items-center gap-1"><.icon
          name="hero-bookmark"
          class="size-4"
        /> Editor’s pick</span>
      </div>
      <h3 :if={@style != :voice} class="community-title">
        <.link
          id={@id <> "-title"}
          navigate={graph_path(@graph, nil, @grid_nav_params)}
          class="hover:text-primary focus-visible:outline-primary"
        >
          {@title}
        </.link>
      </h3>

      <.link
        :if={@preview && @matches == []}
        id={@id <> "-preview"}
        navigate={graph_path(@graph, @preview.id, @grid_nav_params)}
        class="community-preview group"
      >
        <span class="flex items-center gap-1.5 text-xs font-semibold text-muted-content">
          <.icon name={preview_icon(@preview.kind)} class="size-4 shrink-0" />
          {preview_label(@preview)}
        </span>
        <span class="community-excerpt">{@preview.text}</span>
        <span
          :if={@style in [:spotlight, :voice]}
          class="mt-2 inline-flex items-center gap-1.5 text-sm font-semibold text-primary group-hover:underline"
        >
          {case @preview.kind do
            "question" -> "Explore this question"
            "user" -> "Read this thought"
            _ -> "Read the response"
          end}
          <.icon name="hero-arrow-right" class="size-4" />
        </span>
      </.link>
      <h3 :if={@style == :voice} class="mb-3 text-sm text-muted-content">
        In
        <.link
          id={@id <> "-title"}
          navigate={graph_path(@graph, nil, @grid_nav_params)}
          class="font-medium text-base-content hover:underline"
        >{@title}</.link>
      </h3>
      <div data-role="community-grid-meta" class="community-meta">
        <%= if @author_name && @author_name != "" do %>
          <.link
            id={@id <> "-creator"}
            navigate={~p"/u/#{@author_name}"}
            class="inline-flex min-h-6 items-center gap-1.5 font-medium text-primary hover:underline"
          >
            <img
              :if={@author_avatar_url && @author_avatar_url != ""}
              src={@author_avatar_url}
              alt=""
              class="h-5 w-5 rounded-full object-cover"
            />
            <.icon
              :if={!@author_avatar_url || @author_avatar_url == ""}
              name="hero-user-circle"
              class="h-4 w-4"
            /> Started by {@author_name}
          </.link>
        <% else %>
          <span id={@id <> "-creator-anonymous"}>Anonymous creator</span>
        <% end %>
        <span :if={@people != []} class="inline-flex items-center gap-1.5">
          <span class="isolate flex -space-x-1.5">
            <.link
              :for={person <- Enum.take(@people, 3)}
              navigate={~p"/u/#{person.username}"}
              aria-label={"Contributor " <> person.username}
              title={person.username}
              class="flex size-6 items-center justify-center rounded-full border-2 border-base-100 bg-base-200 text-xs font-semibold text-base-content hover:z-10"
            >
              <img
                :if={person.avatar not in [nil, ""]}
                alt=""
                src={person.avatar}
                loading="lazy"
                class="size-full rounded-full object-cover"
              />
              <span :if={person.avatar in [nil, ""]}>{String.upcase(String.first(person.username))}</span>
            </.link>
          </span>
          <% people_count = length(@people) + if(@graph.author_id, do: 1, else: 0) %>
          {people_count} {if people_count == 1, do: "contributor", else: "contributors"}
        </span>
        <span :if={@graph.questions > 0}>{@graph.questions} {if @graph.questions == 1,
          do: "question",
          else: "questions"}</span>
        <span :if={@graph.thoughts > 0}>{@graph.thoughts} {if @graph.thoughts == 1,
          do: "thought",
          else: "thoughts"}</span>
        <span class="tabular-nums">{idea_count_label(@node_count)}</span>
        <.link
          :if={@preview && @can_join && @matches == []}
          id={@id <> "-join"}
          navigate={graph_path(@graph, @preview.id, Keyword.put(@grid_nav_params, :ask, true))}
          class="inline-flex min-h-8 items-center gap-1 font-medium text-primary hover:underline"
        >
          <.icon name="hero-chat-bubble-left-right" class="size-4" /> Join in
          <span class="sr-only">on {@title}</span>
        </.link>
        <div :if={@tags != []} class="flex w-full flex-wrap items-center gap-2">
          <.link
            :for={tag <- @tags}
            patch={browse_path(@browse_params, %{"tag" => Graphs.normalize_tag(tag)})}
            class="inline-flex min-h-7 max-w-full items-center rounded-full bg-base-200 px-2.5 font-medium text-muted-content wrap-anywhere hover:text-primary hover:underline focus-visible:outline-primary"
          >
            {tag_label(tag)}
          </.link>
        </div>
        <button
          :if={@tags == [] and @can_generate_tags}
          id={@id <> "-generate-tags"}
          type="button"
          phx-click="generate_tags"
          phx-value-identifier={@graph.slug || @graph.title}
          disabled={@generating_tags?}
          class="daisy-btn daisy-btn-ghost daisy-btn-xs gap-1 font-medium text-primary disabled:cursor-wait disabled:opacity-60"
        >
          <.icon
            name={if(@generating_tags?, do: "hero-arrow-path", else: "hero-sparkles")}
            class={tag_generation_icon_class(@generating_tags?)}
          />
          {if(@generating_tags?, do: "Generating...", else: "Generate tags")}
        </button>
      </div>
      <div :if={@matches != []} class="mt-2 space-y-2">
        <.link
          :for={match <- @matches}
          id={@id <> "-node-#{Map.get(match, :id) || Map.get(match, "id")}"}
          navigate={graph_path(@graph, Map.get(match, :id) || Map.get(match, "id"), @grid_nav_params)}
          class="group block rounded-r-md border-l-2 border-line bg-base-200 px-3 py-2.5 transition hover:border-primary hover:bg-primary/12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
        >
          <div class="flex items-start justify-between gap-3">
            <span class="text-sm font-semibold leading-5 text-base-content group-hover:text-primary">
              {Map.get(match, :title)}
            </span>
            <span
              :if={match.search_preview_label == "Source"}
              class="shrink-0 text-xs font-medium text-muted-content"
            >
              Source
            </span>
          </div>
          <p
            :if={show_match_preview?(match)}
            class="mt-1 line-clamp-2 text-sm leading-5 text-muted-content"
          >
            {Map.get(match, :search_preview)}
          </p>
        </.link>
      </div>
    </article>
    """
  end

  defp show_match_preview?(%{search_preview: nil}), do: false

  defp show_match_preview?(%{
         search_preview_label: "Title",
         search_preview: preview,
         title: title
       }) do
    excerpt = preview |> String.trim("…") |> String.trim()
    not String.contains?(title, excerpt)
  end

  defp show_match_preview?(%{search_preview: preview, full_title: title}), do: preview != title

  defp mark_tags_generating(socket, title, pid) do
    monitor_ref = if is_pid(pid), do: Process.monitor(pid)

    timer_ref =
      Process.send_after(self(), {:tag_generation_timeout, title}, @tag_generation_timeout_ms)

    assign(socket,
      generating_tags: MapSet.put(socket.assigns.generating_tags, title),
      tag_generation_jobs:
        Map.put(socket.assigns.tag_generation_jobs, title, %{
          monitor_ref: monitor_ref,
          timer_ref: timer_ref
        })
    )
    |> load_results()
  end

  defp clear_tag_generation(socket, title) do
    {job, jobs} = Map.pop(socket.assigns.tag_generation_jobs, title)

    if job do
      if job.monitor_ref, do: Process.demonitor(job.monitor_ref, [:flush])
      Process.cancel_timer(job.timer_ref)
    end

    assign(socket,
      generating_tags: MapSet.delete(socket.assigns.generating_tags, title),
      tag_generation_jobs: jobs
    )
  end

  defp job_for_monitor(jobs, monitor_ref) do
    Enum.find(jobs, fn {_title, job} -> job.monitor_ref == monitor_ref end)
  end

  defp tag_generation_icon_class(true), do: "h-3 w-3 animate-spin"
  defp tag_generation_icon_class(false), do: "h-3 w-3"

  defp admin?(%{is_admin: true}), do: true
  defp admin?(_user), do: false

  defp tagged?(%{tags: tags}) when is_list(tags), do: tags != []
  defp tagged?(_graph), do: false

  defp visible_tags(graph, selected_tag) do
    tags =
      (Map.get(graph, :tags, []) || [])
      |> Enum.map(&String.trim/1)
      |> Enum.reject(&(&1 == ""))
      |> Enum.uniq_by(&Graphs.normalize_tag/1)

    case Enum.find(tags, fn tag ->
           selected_tag && Graphs.normalize_tag(tag) == Graphs.normalize_tag(selected_tag)
         end) do
      nil -> tags
      matching_tag -> [matching_tag | Enum.reject(tags, &(&1 == matching_tag))]
    end
  end

  defp load_results(socket, updated_tags \\ %{}) do
    result =
      Graphs.browse_public_graphs(
        search: socket.assigns.search_term,
        tag: socket.assigns.active_tag,
        category: socket.assigns.active_category,
        size: socket.assigns.active_size,
        sort: socket.assigns.sort,
        page: socket.assigns.page,
        page_size: @limit
      )

    entries =
      Enum.map(result.entries, fn item ->
        case Map.fetch(updated_tags, item.id) do
          {:ok, tags} -> put_in(item.graph.tags, tags)
          :error -> item
        end
      end)

    discover? =
      socket.assigns.active_category == "discover" && socket.assigns.search_term == "" &&
        result.page == 1

    {spotlight, rest} = if discover?, do: Enum.split(entries, 2), else: {[], entries}

    voices =
      if discover? do
        rest
        |> Enum.filter(&(&1.preview && &1.preview.kind in ["question", "user"]))
        |> Enum.sort_by(
          &{String.length(&1.preview.text) < 45, &1.people == [], &1.preview.kind != "user"}
        )
        |> Enum.uniq_by(&(&1.preview.user_id || &1.graph.author_id))
        |> Enum.take(2)
      else
        []
      end

    more = rest -- voices

    canonical_params =
      socket.assigns.browse_params
      |> Map.take(["tag"])
      |> Map.put(
        "category",
        if(is_nil(socket.assigns.active_tag),
          do: if(socket.assigns.active_category == "all", do: "all")
        )
      )
      |> Map.put("page", if(result.page > 1, do: result.page))

    noindex =
      socket.assigns.active_category == "active" or socket.assigns.search_term != "" or
        socket.assigns.active_size != "all" or
        (socket.assigns.active_category == "curated" and not is_nil(socket.assigns.active_tag)) or
        socket.assigns.sort != "newest" or
        (not is_nil(socket.assigns.active_tag) and result.total_count == 0) or
        socket.assigns.page != result.page

    creators =
      Graphs.list_public_creators(socket.assigns.active_tag,
        exclude_user_id: socket.assigns.current_user && socket.assigns.current_user.id
      )

    return_path = browse_path(socket.assigns.browse_params, %{"page" => result.page})
    grid_nav_params = if return_path == "/community", do: [], else: [community: return_path]

    title =
      page_title(
        socket.assigns.search_term,
        socket.assigns.active_tag,
        socket.assigns.active_category,
        socket.assigns.active_size
      )

    socket
    |> assign(
      total_count: result.total_count,
      has_creators?: creators != [],
      spotlight?: spotlight != [],
      voices?: voices != [],
      more?: more != [],
      grid_nav_params: grid_nav_params,
      page: result.page,
      page_count: result.page_count,
      page_size: result.page_size,
      page_title: if(result.page > 1, do: title <> " · Page #{result.page}", else: title),
      page_description: page_description(socket.assigns.active_tag),
      canonical_url: DialecticWeb.Endpoint.url() <> browse_path(canonical_params),
      noindex: noindex
    )
    |> stream(:spotlight, spotlight, reset: true)
    |> stream(:voices, voices, reset: true)
    |> stream(:graphs, more, reset: true)
    |> stream(:creators, creators, reset: true)
  end

  defp stream_topics(socket, opts \\ []) do
    reset? = Keyword.get(opts, :reset, true)
    offset = if reset?, do: 0, else: socket.assigns.visible_topic_count

    result =
      Graphs.search_public_tags(socket.assigns.topic_filter, limit: @topic_limit, offset: offset)

    socket =
      if reset? && socket.assigns.topic_filter == "" do
        popular =
          result.topics
          |> Enum.take(7)
          |> Enum.map(fn {tag, count} ->
            %{id: Graphs.normalize_tag(tag), tag: tag, count: count}
          end)

        stream(socket, :popular, popular, reset: true)
      else
        socket
      end

    socket
    |> assign(
      visible_topic_count: offset + length(result.topics),
      more_topics?: result.has_more?
    )
    |> stream(
      :topics,
      Enum.map(result.topics, fn {tag, _count} ->
        %{id: Graphs.normalize_tag(tag), tag: tag}
      end),
      reset: reset?
    )
  end

  defp close_topics do
    JS.remove_attribute("open", to: "#community-topic-panel")
    |> JS.focus(to: "#community-results-heading")
  end

  defp collection_path(params, "discover") do
    params = Map.delete(params, "sort")

    browse_path(params, %{"category" => if(Map.drop(params, ["category"]) != %{}, do: "discover")})
  end

  defp collection_path(params, category), do: browse_path(params, %{"category" => category})

  defp browse_path(params, overrides \\ %{}) do
    params = params |> Map.merge(overrides) |> clean_params()
    if params == %{}, do: ~p"/community", else: ~p"/community?#{params}"
  end

  defp clean_params(params) do
    params
    |> Map.reject(fn {key, value} ->
      value in [nil, ""] or (key == "page" and value in [1, "1"]) or
        (key == "size" and value == "all")
    end)
  end

  defp parse_page(value) when is_binary(value) do
    case Integer.parse(value) do
      {page, ""} when page > 0 -> min(page, 1_000_000)
      _ -> 1
    end
  end

  defp parse_page(_), do: 1

  defp normalize_size(size) when size in ["small", "medium", "large"], do: size
  defp normalize_size(_size), do: "all"

  defp results_heading(search, tag, category, size, sort) do
    cond do
      search != "" -> "Search results for \"#{search}\""
      tag -> "Ideas tagged with \"#{tag_label(tag)}\""
      category == "active" -> "Active discussions"
      category == "discover" -> "Questions worth exploring"
      category == "curated" -> "Curated grids"
      size == "large" -> "Large grids"
      size == "medium" -> "Medium grids"
      size == "small" -> "Small grids"
      sort == "largest" -> "Largest conversations"
      sort == "updated" -> "Recently updated conversations"
      true -> "Latest conversations"
    end
  end

  defp result_count_label(0, _page, _size), do: "0 grids"
  defp result_count_label(1, _page, _size), do: "1 grid"

  defp result_count_label(count, _page, size) when count <= size, do: "#{count} grids"

  defp result_count_label(count, page, size),
    do: "#{(page - 1) * size + 1}–#{min(page * size, count)} of #{count} grids"

  defp trimmed_string(value) when is_binary(value), do: String.trim(value)
  defp trimmed_string(_value), do: ""

  defp resolve_tag(value) do
    case trimmed_string(value) do
      "" -> nil
      tag -> Graphs.public_tag_label(tag) || tag
    end
  end

  defp page_description(nil),
    do:
      "Discover questions, follow different perspectives and build on ideas shared by the RationalGrid community."

  defp page_description(tag) do
    "Explore community grids about #{tag_label(tag)}. Follow questions, compare perspectives, and examine sources shared by the RationalGrid community."
  end

  defp search_scope(category, topic) do
    label =
      case category do
        "curated" -> "Search curated grids"
        "active" -> "Search active discussions"
        _ -> "Search all grids"
      end

    if topic, do: "#{label} about #{tag_label(topic)}", else: label
  end

  defp graph_dom_id(graph, prefix) do
    suffix = graph.slug || Integer.to_string(:erlang.phash2(graph.title || "graph"))
    prefix <> "-" <> suffix
  end

  defp idea_count_label(1), do: "1 idea"
  defp idea_count_label(count), do: "#{count} ideas"

  defp display_title(graph) do
    title = Map.get(graph, :title) || "Untitled grid"

    case String.next_grapheme(title) do
      {first, rest} -> String.upcase(first) <> rest
      nil -> "Untitled grid"
    end
  end

  defp page_title(search, tag, category, size) do
    cond do
      is_binary(tag) and tag != "" -> "Tagged: #{tag_label(tag)} · Community"
      category == "discover" -> "Discover · Community"
      category == "active" -> "Active discussions · Community"
      category == "curated" -> "Curated Grids · Community"
      is_binary(search) and search != "" -> "Search · Community"
      size == "large" -> "Large Grids · Community"
      size == "medium" -> "Medium Grids · Community"
      size == "small" -> "Small Grids · Community"
      true -> "Community Grids"
    end
  end
end
