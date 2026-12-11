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
          "Explore work shared from the RationalGrid AI workshop. Follow questions, compare perspectives, and build on ideas together.",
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
        category when category in ["curated", "all"] -> category
        _ -> nil
      end

    legacy_size = %{"seedlings" => "small", "deep_dives" => "large"}[params["category"]]
    size = normalize_size(params["size"] || legacy_size)

    category =
      category_param ||
        if(search != "" or tag != nil or size != "all", do: "all", else: "curated")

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
       search_form: to_form(%{"search" => search})
     )
     |> load_results()
     |> stream_topics()}
  end

  @impl true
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
        <div class="mx-auto w-full max-w-6xl px-4 py-4 sm:px-6 sm:py-6">
          <header
            id="community-page-header"
            class="grid gap-3 border-b border-line pb-4 sm:grid-cols-[minmax(0,1fr)_minmax(16rem,23rem)] sm:items-center sm:gap-6"
          >
            <div>
              <h1
                id="community-page-title"
                class="font-serif text-3xl font-semibold tracking-tight sm:text-4xl"
              >
                {if @active_tag, do: "#{tag_label(@active_tag)} grids", else: "Community grids"}
              </h1>
              <p :if={is_nil(@active_tag)} class="mt-1 text-sm text-muted-content">
                Explore questions and ideas shared by the community.
              </p>
              <p :if={@active_tag} id="community-topic-description" class="sr-only">
                {@page_description}
              </p>
            </div>
            <.form
              for={@search_form}
              id="community-search-form"
              role="search"
              aria-label="Search community grids"
              phx-change="search"
              phx-submit="search"
              class="relative"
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
                placeholder="Question, phrase, or source"
                phx-debounce="300"
                class="daisy-input min-h-11 w-full pl-9 text-base placeholder:text-muted-content sm:text-sm"
                autocomplete="off"
              />
            </.form>
          </header>

          <div
            id="community-browser"
            class="mt-4 grid items-start gap-3 lg:grid-cols-[13rem_minmax(0,1fr)] lg:gap-5"
          >
            <aside aria-label="Topics" class="min-w-0 lg:sticky lg:top-14">
              <div
                id="community-topic-controller"
                phx-hook="CommunityTopicDisclosure"
                phx-update="ignore"
              >
              </div>
              <details
                id="community-topic-panel"
                phx-mounted={JS.ignore_attributes("open")}
                class="daisy-collapse group rounded-lg border border-line bg-base-100"
              >
                <summary class="daisy-collapse-title flex min-h-11 cursor-pointer list-none items-center justify-between gap-2 px-3 py-2 text-sm font-semibold">
                  <span class="flex items-center gap-2">
                    <.icon name="hero-tag" class="size-4 text-muted-content" /> Browse topics
                  </span>
                  <.icon
                    name="hero-chevron-down"
                    class="h-4 w-4 text-muted-content transition group-open:rotate-180"
                  />
                </summary>
                <div class="daisy-collapse-content border-t border-line px-2 pb-2 pt-2">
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
                    class="mt-1 grid max-h-40 grid-cols-2 gap-0.5 overflow-y-auto lg:max-h-64 lg:grid-cols-1"
                  >
                    <%= for {id, topic} <- @streams.topics do %>
                      <.link
                        id={id}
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
            </aside>

            <section id="community-search" aria-label="Community grid results" class="min-w-0">
              <div id="community-results-heading" class="mb-2 scroll-mt-14">
                <div class="flex min-h-11 flex-wrap items-center justify-between gap-x-3 gap-y-2">
                  <nav
                    id="community-format-filters"
                    aria-label="Grid collections"
                    class="daisy-join rounded-field border border-line bg-base-100"
                  >
                    <%= for {category, label} <- [{"curated", "Curated grids"}, {"all", "All grids"}] do %>
                      <.link
                        id={"community-format-#{category}"}
                        patch={browse_path(@browse_params, %{"category" => category})}
                        aria-current={if @active_category == category, do: "page"}
                        class={[
                          "daisy-join-item daisy-btn daisy-btn-sm min-h-9 shrink-0 focus-visible:z-10",
                          if(@active_category == category,
                            do: "daisy-btn-soft daisy-btn-primary",
                            else: "daisy-btn-ghost text-muted-content"
                          )
                        ]}
                      >{label}</.link>
                    <% end %>
                  </nav>
                  <p
                    id="community-result-count"
                    role="status"
                    class="text-sm text-muted-content tabular-nums"
                  >
                    {result_count_label(@total_count, @page, @page_size)}
                  </p>
                </div>
                <h2 class={[
                  if(@search_term != "" || @active_size != "all",
                    do: "mt-2 wrap-anywhere text-sm font-semibold text-base-content",
                    else: "sr-only"
                  )
                ]}>
                  {results_heading(@search_term, @active_tag, @active_category, @active_size)}
                </h2>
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
                <p class="font-semibold text-base-content">No matching grids</p>
                <p class="mt-1 text-sm text-muted-content">Try a different search or topic.</p>
                <.link
                  :if={@active_category != "all"}
                  id="community-empty-reset"
                  patch={browse_path(@browse_params, %{"category" => "all"})}
                  class="mt-4 inline-flex text-sm font-semibold text-primary underline underline-offset-4"
                >Search all grids</.link>
              </div>
              <div
                id="community-grid-list"
                phx-update="stream"
                class={[
                  "daisy-list overflow-hidden rounded-lg border border-line bg-base-100",
                  @total_count == 0 && "hidden"
                ]}
              >
                <%= for {id, item} <- @streams.graphs do %>
                  <.community_grid_row
                    id={id}
                    graph={item.graph}
                    author_name={item.author_name}
                    author_avatar_url={item.author_avatar_url}
                    matches={Map.get(item, :matches, [])}
                    selected_tag={@active_tag}
                    browse_params={@browse_params}
                    grid_nav_params={@grid_nav_params}
                    can_generate_tags={admin?(@current_user)}
                    generating_tags={@generating_tags}
                  />
                <% end %>
              </div>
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
                class="mt-4 flex flex-wrap items-center gap-x-2 gap-y-1 border-t border-line pt-2"
              >
                <p class="text-sm text-muted-content">Have a question of your own?</p>
                <.link
                  id="community-contribute-create-grid"
                  href={start_grid_path(@current_user)}
                  class="daisy-btn daisy-btn-ghost daisy-btn-sm text-primary"
                >Create a grid<.icon name="hero-arrow-right" class="h-4 w-4" /></.link>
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
    tags = visible_tags(assigns.graph, assigns.selected_tag)

    assigns =
      assigns
      |> assign(:title, display_title(assigns.graph))
      |> assign(:tags, tags)
      |> assign(:node_count, graph_node_count(assigns.graph))
      |> assign(:generating_tags?, MapSet.member?(assigns.generating_tags, assigns.graph.title))

    ~H"""
    <article
      id={@id}
      data-role="community-grid-row"
      class="daisy-list-row block rounded-none px-4 py-3 transition-colors hover:bg-base-200 sm:px-5"
    >
      <h3>
        <.link
          id={@id <> "-title"}
          navigate={graph_path(@graph, nil, @grid_nav_params)}
          class="font-serif text-lg leading-snug font-medium wrap-anywhere text-base-content transition-colors hover:text-primary focus-visible:rounded-sm focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-primary sm:text-xl"
        >
          {@title}
        </.link>
      </h3>

      <div
        data-role="community-grid-meta"
        class="mt-1.5 flex flex-wrap items-center gap-x-2 gap-y-1 text-xs text-muted-content"
      >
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
            /> By {@author_name}
          </.link>
        <% else %>
          <span id={@id <> "-creator-anonymous"}>Anonymous creator</span>
        <% end %>
        <span class="daisy-badge daisy-badge-ghost daisy-badge-sm tabular-nums">
          {idea_count_label(@node_count)}
        </span>
        <.link
          :for={tag <- @tags}
          patch={browse_path(@browse_params, %{"tag" => Graphs.normalize_tag(tag)})}
          class={[
            "h-auto min-h-6 max-w-full px-2 text-left font-medium wrap-anywhere hover:underline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary",
            DialecticWeb.GridCardComp.tag_pill_classes(tag)
          ]}
        >
          {tag_label(tag)}
        </.link>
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
      socket.assigns.search_term != "" or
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
      grid_nav_params: grid_nav_params,
      page: result.page,
      page_count: result.page_count,
      page_size: result.page_size,
      page_title: if(result.page > 1, do: title <> " · Page #{result.page}", else: title),
      page_description: page_description(socket.assigns.active_tag),
      canonical_url: DialecticWeb.Endpoint.url() <> browse_path(canonical_params),
      noindex: noindex
    )
    |> stream(:graphs, entries, reset: true)
    |> stream(:creators, creators, reset: true)
  end

  defp stream_topics(socket, opts \\ []) do
    reset? = Keyword.get(opts, :reset, true)
    offset = if reset?, do: 0, else: socket.assigns.visible_topic_count

    result =
      Graphs.search_public_tags(socket.assigns.topic_filter, limit: @topic_limit, offset: offset)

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

  defp results_heading(search, tag, category, size) do
    cond do
      search != "" -> "Search results for \"#{search}\""
      tag -> "Ideas tagged with \"#{tag_label(tag)}\""
      category == "curated" -> "Curated grids"
      size == "large" -> "Large grids"
      size == "medium" -> "Medium grids"
      size == "small" -> "Small grids"
      true -> "All community grids"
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
      "Explore work shared from the RationalGrid AI workshop. Follow questions, compare perspectives, and build on ideas together."

  defp page_description(tag) do
    "Explore community grids about #{tag_label(tag)}. Follow questions, compare perspectives, and examine sources shared by the RationalGrid community."
  end

  defp search_scope(category, topic) do
    label = if category == "curated", do: "Search curated grids", else: "Search all grids"

    if topic, do: "#{label} about #{tag_label(topic)}", else: label
  end

  defp graph_dom_id(graph, prefix) do
    suffix = graph.slug || Integer.to_string(:erlang.phash2(graph.title || "graph"))
    prefix <> "-" <> suffix
  end

  defp graph_node_count(%{node_count: count}) when is_integer(count), do: count

  defp graph_node_count(graph) do
    nodes =
      (Map.get(graph, :data) || %{})
      |> then(fn data -> Map.get(data, "nodes") || Map.get(data, :nodes) || [] end)

    if is_list(nodes) do
      Enum.count(nodes, fn node ->
        Map.get(node, "compound", Map.get(node, :compound, false)) != true
      end)
    else
      0
    end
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
      category == "curated" -> "Curated Grids · Community"
      is_binary(search) and search != "" -> "Search · Community"
      size == "large" -> "Large Grids · Community"
      size == "medium" -> "Medium Grids · Community"
      size == "small" -> "Small Grids · Community"
      true -> "Community Grids"
    end
  end
end
