defmodule DialecticWeb.OutlineGraphLive do
  use DialecticWeb, :live_view

  import Ecto.Query, only: [from: 2]

  alias Dialectic.Accounts
  alias Dialectic.Accounts.User
  import DialecticWeb.ReadingStyles
  alias Dialectic.Repo
  alias Dialectic.Responses.RequestQueue
  alias Dialectic.DbActions.Notes
  alias Dialectic.Graph.GraphActions
  alias Dialectic.Follows
  alias Dialectic.Highlights
  alias Dialectic.Linear.ThreadedConv
  alias DialecticWeb.ColUtils
  alias DialecticWeb.GraphHelpers
  alias DialecticWeb.GridChat
  alias DialecticWeb.HighlightShare
  alias DialecticWeb.NodeSearch
  alias DialecticWeb.Utils.NodeTitleHelper
  alias DialecticWeb.Utils.UserUtils
  alias Phoenix.PubSub

  require Logger

  on_mount {DialecticWeb.UserAuth, :mount_current_user}
  on_mount DialecticWeb.GraphAccess

  @impl true
  def mount(%{"graph_name" => graph_id_uri} = params, session, socket) do
    graph_id = URI.decode(graph_id_uri)
    socket = assign(socket, :llm_actor_id, session["llm_actor_id"] || "graph:#{graph_id}")

    case Dialectic.DbActions.Graphs.get_graph_by_slug_or_title(graph_id) do
      nil ->
        socket =
          socket
          |> put_flash(:error, "Graph not found: #{graph_id}")
          |> redirect(to: ~p"/")

        {:ok, socket}

      graph_db ->
        token_param = Map.get(params, "token")

        has_access =
          Dialectic.DbActions.Sharing.can_access?(
            socket.assigns[:current_user],
            graph_db,
            token_param
          )

        if has_access do
          try do
            {:ok, mount_graph(socket, graph_db, token_param), layout: false}
          rescue
            e ->
              Logger.error(
                "Error loading reader view for #{graph_id}: #{Exception.format(:error, e, __STACKTRACE__)}"
              )

              socket =
                socket
                |> put_flash(:error, "Error loading graph: #{graph_id}")
                |> redirect(to: ~p"/")

              {:ok, socket}
          end
        else
          socket =
            socket
            |> put_flash(:error, "You do not have permission to view this graph.")
            |> redirect(to: ~p"/")

          {:ok, socket}
        end
    end
  end

  @impl true
  def handle_params(params, _uri, socket) do
    socket = DialecticWeb.GridNavigation.assign_return(socket, params)

    socket =
      assign(
        socket,
        :nav_params,
        DialecticWeb.GridNavigation.with_return(
          socket.assigns.nav_params,
          socket.assigns.grid_return
        )
      )

    branch_root = current_selected_node(socket.assigns.graph_id, params["branch"])
    path_endpoint = current_selected_node(socket.assigns.graph_id, params["path"])

    selected_node =
      if params["node"] do
        resolve_target_node(socket.assigns.graph_id, params)
      else
        branch_root || path_endpoint || resolve_target_node(socket.assigns.graph_id, params)
      end

    previous_node_id = socket.assigns.selected_node_id

    socket =
      if socket.assigns.search_highlight &&
           (!selected_node || socket.assigns.search_highlight.node_id != selected_node.id) do
        assign(socket, :search_highlight, nil)
      else
        socket
      end

    highlight_id = Map.get(params, "highlight")

    share_highlight =
      HighlightShare.highlight_for_graph(socket.assigns.graph_struct, highlight_id)

    highlight_id = if share_highlight, do: highlight_id

    selected_node =
      if share_highlight,
        do:
          current_selected_node(socket.assigns.graph_id, share_highlight.node_id) || selected_node,
        else: selected_node

    requested_path_ids =
      cond do
        branch_root ->
          DialecticWeb.GridJourney.branch_ids(socket.assigns.graph_id, branch_root.id)

        path_endpoint ->
          socket.assigns.graph_id |> build_selected_path(path_endpoint) |> Enum.map(& &1.id)

        true ->
          []
      end

    path_focus_ids =
      if selected_node && selected_node.id in requested_path_ids,
        do: requested_path_ids,
        else: []

    socket =
      socket
      |> assign(:linked_quote, share_highlight)
      |> assign(:reader_branch_root, if(branch_root && path_focus_ids != [], do: branch_root.id))
      |> assign(:path_focus_ids, path_focus_ids)
      |> assign_selected_node(selected_node)
      |> maybe_scroll_to_reader_node(previous_node_id, selected_node, highlight_id)
      |> push_highlights()
      |> maybe_scroll_to_highlight(highlight_id)
      |> assign_share_metadata(share_highlight)

    socket =
      if params["tools"] == "reading-style",
        do: push_event(socket, "open_reader_tools", %{}),
        else: socket

    if connected?(socket) && selected_node && previous_node_id != selected_node.id do
      Dialectic.ReadingPositions.remember(
        socket.assigns.current_user,
        socket.assigns.graph_id,
        selected_node.id
      )
    end

    if params["ask"] == "true" do
      handle_event("open_follow_up", %{"id" => params["node"]}, socket)
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_info({:other_user_change, sender_pid}, socket) do
    if self() == sender_pid do
      {:noreply, socket}
    else
      {:noreply, refresh_outline(socket)}
    end
  end

  @impl true
  def handle_info({:llm_request_complete, node_id}, socket) do
    {:noreply,
     socket
     |> refresh_outline()
     |> update(:selection_pending_node_ids, &MapSet.delete(&1, node_id))}
  end

  @impl true
  def handle_info(:refresh_pending_responses, socket) do
    {:noreply,
     socket
     |> assign(:pending_refresh_timer, nil)
     |> refresh_outline()}
  end

  @impl true
  def handle_info({:created, highlight}, socket) do
    highlight = Dialectic.Repo.preload(highlight, :links)
    highlights = [highlight | socket.assigns.highlights]

    {:noreply,
     socket
     |> assign(highlights: highlights)
     |> assign_visible_highlights()
     |> push_highlights()}
  end

  @impl true
  def handle_info({:updated, highlight}, socket) do
    highlight = Dialectic.Repo.preload(highlight, :links)

    highlights =
      Enum.map(socket.assigns.highlights, fn current_highlight ->
        if current_highlight.id == highlight.id, do: highlight, else: current_highlight
      end)

    {:noreply,
     socket
     |> assign(highlights: highlights)
     |> assign_visible_highlights()
     |> push_highlights()}
  end

  @impl true
  def handle_info({:deleted, highlight}, socket) do
    highlights =
      Enum.reject(socket.assigns.highlights, fn current_highlight ->
        current_highlight.id == highlight.id
      end)

    {:noreply,
     socket
     |> assign(highlights: highlights)
     |> assign_visible_highlights()
     |> push_highlights()}
  end

  @impl true
  def handle_info(:close_share_modal, socket) do
    {:noreply, assign(socket, show_share_modal: false, selected_share_highlight: nil)}
  end

  @impl true
  def handle_info({:selection_action, params}, socket) do
    socket = clear_flash(socket, :error)

    result =
      case GraphHelpers.check_selection_action_allowed(socket) do
        {:error, :locked} ->
          {:noreply, put_flash(socket, :error, "This graph is locked")}

        {:error, :unauthenticated} ->
          {:noreply,
           socket
           |> assign(show_login_modal: true)
           |> put_flash(:error, "Sign in to use passage actions. Your draft will stay here.")}

        :ok ->
          case DialecticWeb.SelectionActions.perform(socket, params) do
            {:ok, result} -> finish_selection_action(socket, result)
            {:error, message} -> {:noreply, put_flash(socket, :error, message)}
          end
      end

    GraphHelpers.acknowledge_selection(result, params)
  end

  @impl true
  def handle_info({:answer_action, params}, socket) do
    case DialecticWeb.AnswerActions.perform(socket, params) do
      {:ok, %{kind: :bookmark} = result} ->
        bookmarked_node_ids =
          if result.bookmarked,
            do: MapSet.put(socket.assigns.bookmarked_node_ids, result.node_id),
            else: MapSet.delete(socket.assigns.bookmarked_node_ids, result.node_id)

        {:noreply,
         socket
         |> assign(:bookmarked_node_ids, bookmarked_node_ids)
         |> push_event("selection:result", %{
           request_id: params["request_id"],
           status: "ok",
           bookmarked: result.bookmarked
         })}

      {:ok, result} ->
        {:noreply, socket} = finish_selection_action(socket, result)

        {:noreply,
         push_event(socket, "selection:result", %{request_id: params["request_id"], status: "ok"})}

      {:error, message} ->
        {:noreply,
         push_event(socket, "selection:result", %{
           request_id: params["request_id"],
           status: "error",
           message: message
         })}
    end
  end

  @impl true
  def handle_info(_msg, socket), do: {:noreply, socket}

  @impl true
  def handle_event(
        "reply-and-answer",
        %{"vertex" => %{"content" => question}, "node_id" => node_id},
        socket
      ) do
    params = %{"action" => "ask_question", "input" => question, "nodeId" => node_id}

    if Enum.any?(socket.assigns.visible_reading_chain, &(&1.id == node_id)) do
      case DialecticWeb.AnswerActions.perform(socket, params) do
        {:ok, result} ->
          {:noreply, socket} = finish_selection_action(socket, result)
          {:reply, %{}, socket}

        {:error, message} ->
          {:reply, %{error: message}, put_flash(socket, :error, message)}
      end
    else
      {:reply, %{error: "Choose an existing response to ask about."}, socket}
    end
  end

  def handle_event("open_grid_history", _params, socket) do
    send_update(DialecticWeb.GridHistoryComp, id: "grid-history-comp", refresh: true)
    {:noreply, socket}
  end

  def handle_event("preview_reader_appearance", %{"user" => params}, socket) do
    {style, params} = apply_reading_style(params)
    params = Map.take(params, ["reading_font", "reading_density"])
    user = struct(User, socket.assigns.appearance_preferences)
    changeset = Accounts.change_user_appearance(user, params)

    socket =
      assign(socket,
        reader_style: style,
        reader_appearance_form: to_form(Map.put(changeset, :action, :validate)),
        reader_appearance_status: nil
      )

    socket =
      if changeset.valid? do
        assign(
          socket,
          :appearance_preferences,
          User.appearance_preferences(Ecto.Changeset.apply_changes(changeset))
        )
      else
        socket
      end

    {:noreply, socket}
  end

  @impl true
  def handle_event("save_reader_appearance", %{"style" => style}, socket)
      when style in ["book", "screen", "large_print", "compact"] do
    handle_event("save_reader_appearance", %{"user" => %{"reading_style" => style}}, socket)
  end

  def handle_event("save_reader_appearance", %{"user" => params}, socket) do
    {:noreply, DialecticWeb.ReadingStyles.save_appearance(socket, params)}
  end

  @impl true
  def handle_event("toggle_answer_drawer", %{"id" => node_id}, socket) do
    node = Enum.find(socket.assigns.visible_reading_chain, &(&1.id == node_id))

    if socket.assigns.can_edit && node && contribution_target?(node) do
      open_node_id = if socket.assigns.answer_drawer_node_id == node_id, do: nil, else: node_id

      if open_node_id do
        handle_event("open_follow_up", %{"id" => open_node_id}, socket)
      else
        {:noreply, assign(socket, :answer_drawer_node_id, nil)}
      end
    else
      {:noreply, socket}
    end
  end

  def handle_event("toggle_outline_branch", %{"id" => id}, socket) do
    socket =
      if Enum.any?(socket.assigns.outline_nodes, &(&1.id == id)),
        do: update(socket, :expanded_outline_ids, &toggle_membership(&1, id)),
        else: socket

    {:noreply, socket}
  end

  def handle_event("toggle_outline_comments", %{"id" => id}, socket) do
    socket =
      if Enum.any?(socket.assigns.outline_nodes, &(&1.id == id)) do
        socket
        |> update(:expanded_comment_ids, &toggle_membership(&1, id))
        |> update(:expanded_outline_ids, &MapSet.put(&1, id))
      else
        socket
      end

    {:noreply, socket}
  end

  def handle_event("open_follow_up", params, socket) do
    chain = socket.assigns.visible_reading_chain
    target = params["id"] || socket.assigns.selected_node_id

    node =
      case Enum.drop_while(chain, &(&1.id != target)) do
        [current | rest] ->
          cond do
            params["id"] && contribution_target?(current) ->
              current

            current.class in ["question", "origin"] || current.id == "1" ->
              Enum.find(rest, &contribution_target?/1) ||
                if(contribution_target?(current), do: current)

            contribution_target?(current) ->
              current

            true ->
              nil
          end

        [] ->
          nil
      end

    if socket.assigns.can_edit && node do
      {:noreply,
       socket
       |> assign(:answer_drawer_node_id, node.id)
       |> push_event("focus_reader_composer", %{id: node.id})}
    else
      {:noreply, socket}
    end
  end

  def handle_event("close_answer_drawer", %{"node_id" => node_id}, socket) do
    if socket.assigns.answer_drawer_node_id == node_id do
      {:noreply, assign(socket, :answer_drawer_node_id, nil)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("private_copy", _, socket) do
    GraphHelpers.private_copy(socket, socket.assigns.selected_node_id)
  end

  def handle_event("open_existing_question", %{"id" => id}, socket) do
    target = GraphHelpers.follow_up_target(socket.assigns.graph_id, id)
    handle_event("navigate_to_node", %{"node_id" => target}, socket)
  end

  def handle_event("navigate_to_node", %{"node_id" => node_id}, socket) do
    {:noreply, navigate_to_node(socket, node_id)}
  end

  def handle_event("view_new_thoughts", _params, socket) do
    case List.last(socket.assigns.new_thought_ids) do
      nil ->
        {:noreply, socket}

      node_id ->
        {:noreply,
         socket
         |> assign(new_thought_ids: [], path_focus_ids: [], reader_branch_root: nil)
         |> navigate_to_node(node_id)}
    end
  end

  @impl true
  def handle_event("node_clicked", %{"id" => node_id}, socket) do
    {:noreply, navigate_to_node(socket, node_id)}
  end

  @impl true
  def handle_event("reader_node_viewed", %{"id" => node_id}, socket) do
    reading_node =
      Enum.find(socket.assigns.visible_reading_chain, fn node -> node.id == node_id end)

    if reading_node do
      Dialectic.ReadingPositions.remember(
        socket.assigns.current_user,
        socket.assigns.graph_id,
        reading_node.id
      )

      selected_path = build_selected_path(socket.assigns.graph_id, reading_node)
      selected_path_ids = MapSet.new(Enum.map(selected_path, & &1.id))

      focused_outline_nodes =
        build_chapter_outline_nodes(socket.assigns.outline_nodes, selected_path)

      can_choose_path? =
        can_choose_path?(
          socket.assigns.outline_nodes,
          focused_outline_nodes,
          reading_node.id
        )

      {:noreply,
       assign(socket,
         selected_node_id: node_id,
         share_node: reading_node,
         selected_path: selected_path,
         selected_path_ids: selected_path_ids,
         selected_focus_outline_nodes: focused_outline_nodes,
         can_choose_path?: can_choose_path?
       )}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("choose_path", _params, socket) do
    if socket.assigns.can_choose_path? do
      params = Keyword.put(socket.assigns.nav_params, :path, socket.assigns.selected_node_id)

      {:noreply,
       push_patch(socket,
         to: graph_path(socket.assigns.graph_struct, socket.assigns.selected_node_id, params)
       )}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("show_all_paths", _params, socket) do
    {:noreply,
     push_patch(socket,
       to:
         graph_path(
           socket.assigns.graph_struct,
           socket.assigns.selected_node_id,
           socket.assigns.nav_params
         )
     )}
  end

  @impl true
  def handle_event("note", %{"node" => node_id}, socket) do
    update_reader_bookmark(socket, node_id, :note)
  end

  @impl true
  def handle_event("unnote", %{"node" => node_id}, socket) do
    update_reader_bookmark(socket, node_id, :unnote)
  end

  @impl true
  def handle_event("highlight_clicked", %{"id" => highlight_id} = params, socket) do
    node_id = params["node-id"] || params["node_id"]

    socket =
      if is_binary(node_id) and MapSet.member?(socket.assigns.highlight_node_ids, node_id) do
        push_event(socket, "scroll_to_highlight", %{id: highlight_id})
      else
        push_patch(socket, to: highlight_path(socket, node_id, highlight_id))
      end

    socket =
      if params["source"] == "node_list" do
        socket
      else
        assign(socket, node_highlights_open: nil)
      end

    {:noreply, socket}
  end

  @impl true
  def handle_event("toggle_node_highlights", %{"node-id" => node_id}, socket) do
    open_node_id = if socket.assigns.node_highlights_open == node_id, do: nil, else: node_id
    {:noreply, assign(socket, node_highlights_open: open_node_id)}
  end

  @impl true
  def handle_event("set_prompt_mode", %{"prompt_mode" => mode}, socket) do
    {:noreply, DialecticWeb.WorkspaceSettings.set_prompt_mode(socket, mode)}
  end

  def handle_event("set_graph_visibility", %{"visibility" => visibility}, socket) do
    {:noreply, DialecticWeb.WorkspaceSettings.set_visibility(socket, visibility)}
  end

  def handle_event("toggle_lock_graph", _params, socket) do
    {:noreply, DialecticWeb.WorkspaceSettings.toggle_access(socket, :editing)}
  end

  def handle_event("toggle_public_graph", _params, socket) do
    {:noreply, DialecticWeb.WorkspaceSettings.toggle_access(socket, :visibility)}
  end

  def handle_event("show_login_required", _params, socket) do
    {:noreply, assign(socket, show_login_modal: true)}
  end

  @impl true
  def handle_event("close_login_modal", _params, socket) do
    {:noreply, assign(socket, show_login_modal: false)}
  end

  @impl true
  def handle_event("open_share_modal", params, socket) do
    share_highlight =
      socket.assigns.graph_struct
      |> HighlightShare.highlight_for_graph(Map.get(params, "highlight_id"))

    {:noreply, assign(socket, show_share_modal: true, selected_share_highlight: share_highlight)}
  end

  @impl true
  def handle_event("search_nodes", params, socket) do
    search_term =
      (params["search_term"] || params["value"] || "")
      |> to_string()
      |> String.trim()

    {results, count} = search_reader_nodes(socket.assigns.graph_id, search_term, 10)

    {:noreply,
     socket
     |> assign(
       search_term: search_term,
       search_result_count: count,
       search_result_limit: 10,
       reader_search_form: to_form(%{"search_term" => search_term})
     )
     |> assign(search_results: results)}
  end

  @impl true
  def handle_event("show_more_search_results", _params, socket) do
    limit = socket.assigns.search_result_limit + 10

    {results, count} =
      search_reader_nodes(socket.assigns.graph_id, socket.assigns.search_term, limit)

    {:noreply,
     assign(socket,
       search_results: results,
       search_result_count: count,
       search_result_limit: limit
     )}
  end

  @impl true
  def handle_event("open_search_overlay_click", _params, socket) do
    {:noreply, assign(socket, show_search_overlay: true)}
  end

  @impl true
  def handle_event("open_search_overlay", params, socket) do
    meta = params["metaKey"] in [true, "true"]
    cmd = params["cmdKey"] in [true, "true"]
    editable = params["isEditable"] in [true, "true"]

    if (meta || cmd) && !editable do
      {:noreply, assign(socket, show_search_overlay: true)}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def handle_event("close_search_overlay", _params, socket) do
    {:noreply, clear_reader_search(socket)}
  end

  @impl true
  def handle_event("clear_search_highlight", _params, socket) do
    {:noreply, assign(socket, :search_highlight, nil)}
  end

  @impl true
  def handle_event("search_result_clicked", %{"id" => node_id}, socket) do
    query = socket.assigns.search_term

    highlight =
      if query != "",
        do: %{node_id: node_id, query: query, terms: Dialectic.Search.Query.terms(query)},
        else: nil

    socket =
      socket
      |> clear_reader_search()
      |> assign(:search_highlight, highlight)
      |> then(fn current_socket ->
        if current_socket.assigns.selected_node_id == node_id,
          do: push_event(current_socket, "scroll_to_reader_node", %{id: node_id}),
          else: navigate_to_node(current_socket, node_id)
      end)

    {:noreply, socket}
  end

  @impl true
  def handle_event("restore_presentation", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("close_presentation_setup", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("close_combine_setup", _params, socket), do: {:noreply, socket}

  @impl true
  def handle_event("follow_graph", _params, socket) do
    case socket.assigns[:current_user] do
      nil ->
        {:noreply, assign(socket, show_login_modal: true)}

      user ->
        case Follows.follow_graph(user, socket.assigns.graph_struct) do
          {:ok, _follow} ->
            {:noreply,
             socket
             |> assign(:following_graph?, true)
             |> put_flash(:info, "Grid followed.")}

          {:error, _reason} ->
            {:noreply, put_flash(socket, :error, "Could not follow this grid.")}
        end
    end
  end

  @impl true
  def handle_event("unfollow_graph", _params, socket) do
    case socket.assigns[:current_user] do
      nil ->
        {:noreply, assign(socket, show_login_modal: true)}

      user ->
        {:ok, _count} = Follows.unfollow_graph(user, socket.assigns.graph_struct)

        {:noreply,
         socket
         |> assign(:following_graph?, false)
         |> put_flash(:info, "Grid unfollowed.")}
    end
  end

  defp mount_graph(socket, graph_db, token_param) do
    {_graph_struct, graph} = GraphManager.get_graph(graph_db.title)

    graph_topic = "graph_update:#{graph_db.title}"
    highlights = Highlights.for_reader(graph_db.title, socket.assigns.current_user)
    base_url = DialecticWeb.Endpoint.url()
    canonical = canonical_graph_url(graph_db)
    description = reader_description(graph_db, graph)

    json_ld =
      Jason.encode!(%{
        "@context" => "https://schema.org",
        "@type" => "Article",
        "name" => graph_db.title,
        "headline" => graph_db.title,
        "description" => description,
        "url" => canonical,
        "mainEntityOfPage" => %{"@type" => "WebPage", "@id" => canonical},
        "image" => base_url <> ~p"/images/rationalgrid-social.png",
        "dateModified" => DateTime.to_iso8601(graph_db.updated_at),
        "datePublished" => DateTime.to_iso8601(graph_db.inserted_at),
        "publisher" => %{
          "@type" => "Organization",
          "name" => "RationalGrid",
          "url" => base_url
        },
        "keywords" => graph_db.tags || [],
        "inLanguage" => "en",
        "isAccessibleForFree" => true
      })

    if connected?(socket) do
      PubSub.subscribe(Dialectic.PubSub, graph_topic)
      Highlights.subscribe(graph_db.title, socket.assigns.current_user)
    end

    outline_nodes = build_outline_nodes(graph_db.title, graph)

    resume =
      with %{id: id} = position <-
             Dialectic.ReadingPositions.previous(socket.assigns.current_user, graph_db.title),
           %{} = row <- Enum.find(outline_nodes, &(&1.id == id)) do
        Map.put(position, :title, row.title)
      end

    assign(socket,
      resume: resume,
      graph_id: graph_db.title,
      graph_struct: graph_db,
      graph_creator: if(graph_db.user_id, do: Dialectic.Repo.get(User, graph_db.user_id)),
      graph_topic: graph_topic,
      live_view_topic: graph_topic,
      answer_drawer_node_id: nil,
      expanded_outline_ids: MapSet.new(),
      expanded_comment_ids: MapSet.new(),
      selection_pending_node_ids: RequestQueue.pending_node_ids(graph_db.title),
      pending_refresh_timer: nil,
      user: UserUtils.current_identity(socket.assigns),
      bookmarked_node_ids:
        graph_db.title
        |> Notes.list_noted_node_ids(socket.assigns[:current_user])
        |> MapSet.new(),
      appearance_preferences: User.appearance_preferences(socket.assigns[:current_user]),
      reader_appearance_form:
        to_form(Accounts.change_user_appearance(socket.assigns[:current_user] || %User{})),
      reader_style: reading_style(socket.assigns[:current_user] || %User{}),
      reader_appearance_status: nil,
      token: token_param,
      nav_params: token_params(token_param),
      reader_branch_root: nil,
      can_edit:
        Dialectic.DbActions.Sharing.can_edit?(
          socket.assigns[:current_user],
          graph_db,
          token_param
        ),
      outline_nodes: outline_nodes,
      contributor_names: contributor_names(outline_nodes),
      new_thought_ids: [],
      visible_outline_nodes: outline_nodes,
      selected_focus_outline_nodes: outline_nodes,
      path_focus_ids: [],
      paths_filtered?: false,
      can_choose_path?: false,
      selected_node_id: nil,
      node: nil,
      share_node: nil,
      selected_path: [],
      node_highlights_open: nil,
      highlight_node_ids: MapSet.new(),
      reading_chain: [],
      visible_reading_chain: [],
      reading_terminal: nil,
      next_choices: [],
      compare_context: nil,
      compare_branches: [],
      show_share_modal: false,
      selected_share_highlight: nil,
      show_login_modal: false,
      show_search_overlay: false,
      search_highlight: nil,
      search_term: "",
      reader_search_form: to_form(%{"search_term" => ""}),
      search_results: [],
      search_result_count: 0,
      search_result_limit: 10,
      following_graph?: following_graph?(socket.assigns[:current_user], graph_db),
      highlights: highlights,
      visible_highlights: highlights,
      page_title: graph_db.title,
      page_description: description,
      default_page_description: description,
      canonical_url: canonical,
      og_type: "article",
      og_image: base_url <> ~p"/images/rationalgrid-social.png",
      json_ld: json_ld,
      noindex: !indexable_graph?(graph_db)
    )
    |> GridChat.mount(graph_db.title)
    |> schedule_pending_refresh()
  end

  defp contribution_target?(%{id: "1"}), do: false
  defp contribution_target?(%{class: "origin"}), do: false
  defp contribution_target?(node), do: visible_node?(node)

  defp update_reader_bookmark(socket, node_id, action) do
    case GraphHelpers.handle_note(socket, node_id, action) do
      {:noreply, updated_socket} ->
        {:noreply, updated_socket}

      {:ok, _graph_result, _operation} ->
        GraphManager.save_graph(socket.assigns.graph_id)

        bookmarked_node_ids =
          case action do
            :note -> MapSet.put(socket.assigns.bookmarked_node_ids, node_id)
            :unnote -> MapSet.delete(socket.assigns.bookmarked_node_ids, node_id)
          end

        socket = assign(socket, :bookmarked_node_ids, bookmarked_node_ids)

        {:noreply,
         if(action == :note,
           do: put_flash(socket, :info, "Answer bookmarked in My Learning."),
           else: socket
         )}
    end
  end

  defp canonical_graph_url(%{slug: slug}) when is_binary(slug) and slug != "" do
    DialecticWeb.Endpoint.url() <> "/g/#{slug}"
  end

  defp canonical_graph_url(graph) do
    DialecticWeb.Endpoint.url() <> "/g/#{URI.encode(graph.title)}"
  end

  defp reader_description(graph_db, graph) do
    summary =
      graph
      |> ThreadedConv.prepare_conversation()
      |> Enum.filter(&visible_node?/1)
      |> Enum.find_value(fn node ->
        body = node |> node_body_content() |> sanitize_preview_text()
        if String.length(body) >= 40, do: body
      end)

    case summary do
      nil ->
        "Explore \"#{graph_db.title}\" on RationalGrid. Follow the main thread and compare its branches."

      body ->
        truncate_description("#{graph_db.title}: #{body}", 160)
    end
  end

  defp assign_share_metadata(socket, %{id: _id} = highlight) do
    graph = socket.assigns.graph_struct

    assign(socket,
      page_title: HighlightShare.page_title(graph, highlight),
      page_description: HighlightShare.page_description(graph, highlight),
      canonical_url: HighlightShare.share_url(graph, highlight),
      og_image: DialecticWeb.Endpoint.url() <> ~p"/images/rationalgrid-social.png",
      noindex: true
    )
  end

  defp assign_share_metadata(socket, _highlight) do
    graph = socket.assigns.graph_struct
    canonical = canonical_graph_url(graph)
    description = socket.assigns.default_page_description
    base_url = DialecticWeb.Endpoint.url()

    assign(socket,
      page_title: graph.title,
      page_description: description,
      canonical_url: canonical,
      og_image: base_url <> ~p"/images/rationalgrid-social.png",
      noindex: !indexable_graph?(graph)
    )
  end

  defp indexable_graph?(graph_db) do
    graph_db.is_public == true and graph_db.is_published == true and graph_db.is_deleted != true
  end

  defp following_graph?(%Dialectic.Accounts.User{} = user, graph) do
    Follows.following_graph?(user, graph)
  end

  defp following_graph?(_user, _graph), do: false

  defp refresh_outline(socket) do
    {_graph_struct, graph} = GraphManager.get_graph(socket.assigns.graph_id)
    outline_nodes = build_outline_nodes(socket.assigns.graph_id, graph)

    previous_ids = MapSet.new(socket.assigns.outline_nodes, & &1.id)
    human_ids = for node <- outline_nodes, human_contribution?(node), do: node.id

    new_ids =
      human_ids |> Enum.reject(&MapSet.member?(previous_ids, &1)) |> Enum.sort_by(&sort_key/1)

    pending_ids = Enum.filter(socket.assigns.new_thought_ids ++ new_ids, &(&1 in human_ids))

    selected_node =
      current_selected_node(socket.assigns.graph_id, socket.assigns.selected_node_id) ||
        default_target_node(socket.assigns.graph_id)

    socket
    |> assign(
      outline_nodes: outline_nodes,
      contributor_names: contributor_names(outline_nodes),
      selection_pending_node_ids: RequestQueue.pending_node_ids(socket.assigns.graph_id),
      new_thought_ids: Enum.uniq(pending_ids)
    )
    |> assign_selected_node(selected_node)
    |> schedule_pending_refresh()
  end

  defp schedule_pending_refresh(socket) do
    if connected?(socket) && is_nil(socket.assigns.pending_refresh_timer) &&
         MapSet.size(socket.assigns.selection_pending_node_ids) > 0 do
      assign(
        socket,
        :pending_refresh_timer,
        Process.send_after(self(), :refresh_pending_responses, 1_000)
      )
    else
      socket
    end
  end

  defp human_contribution?(node), do: node.class in ["user", "question"]

  defp contributor_names(nodes) do
    identities =
      nodes
      |> Enum.filter(&human_contribution?/1)
      |> Enum.map(& &1.user)
      |> Enum.reject(&(&1 in [nil, "", "anonymous"]))
      |> Enum.uniq()

    if identities == [] do
      %{}
    else
      Repo.all(
        from user in User, where: user.email in ^identities, select: {user.email, user.username}
      )
      |> Map.new()
    end
  end

  defp contribution_label(node, names) do
    if human_contribution?(node) do
      author =
        case Map.get(names, Map.get(node, :user)) do
          name when is_binary(name) and name != "" -> "@#{name}"
          _ -> if Map.get(node, :user) in [nil, "", "anonymous"], do: "Guest", else: "Participant"
        end

      if(node.class == "user", do: "Thought", else: "Question") <> " · " <> author
    else
      if node.class == "answer",
        do: "AI response",
        else: ColUtils.node_type_label(node.class) <> " · AI"
    end
  end

  defp assign_selected_node(socket, nil) do
    socket
    |> assign(
      selected_node_id: nil,
      node: nil,
      share_node: nil,
      selected_path: [],
      selected_path_ids: MapSet.new(),
      highlight_node_ids: MapSet.new(),
      reading_chain: [],
      visible_reading_chain: [],
      reading_terminal: nil,
      next_choices: [],
      compare_context: nil,
      compare_branches: [],
      visible_outline_nodes: socket.assigns.outline_nodes,
      selected_focus_outline_nodes: socket.assigns.outline_nodes,
      path_focus_ids: [],
      paths_filtered?: false,
      can_choose_path?: false
    )
    |> assign_visible_highlights()
  end

  defp assign_selected_node(socket, selected_node) do
    selected_node = enrich_node(selected_node)

    selected_path = build_selected_path(socket.assigns.graph_id, selected_node)

    continuation = build_reading_chain(socket.assigns.graph_id, selected_node)

    reading_chain =
      selected_path
      |> Enum.drop(-1)
      |> Kernel.++(continuation)
      |> Enum.uniq_by(& &1.id)

    reading_terminal = List.last(reading_chain)
    next_choices = build_next_choices(socket.assigns.graph_id, reading_terminal)

    {compare_context, compare_branches} =
      build_compare_state(socket.assigns.graph_id, selected_node, selected_path)

    selected_path_ids = MapSet.new(Enum.map(selected_path, & &1.id))

    focused_outline_nodes =
      build_chapter_outline_nodes(socket.assigns.outline_nodes, selected_path)

    can_choose_path? =
      can_choose_path?(
        socket.assigns.outline_nodes,
        focused_outline_nodes,
        selected_node.id
      )

    active_focus_outline_nodes =
      outline_rows_for_ids(socket.assigns.outline_nodes, socket.assigns.path_focus_ids)

    paths_filtered? =
      socket.assigns.path_focus_ids != [] and
        Enum.map(active_focus_outline_nodes, & &1.id) !=
          Enum.map(socket.assigns.outline_nodes, & &1.id)

    visible_outline_nodes =
      if paths_filtered?, do: active_focus_outline_nodes, else: socket.assigns.outline_nodes

    visible_reading_chain =
      if paths_filtered? do
        reader_nodes_for_ids(socket.assigns.graph_id, socket.assigns.path_focus_ids)
      else
        reading_chain
      end

    highlight_node_ids =
      visible_reading_chain
      |> Enum.filter(&highlight_container_mounted?/1)
      |> Enum.map(& &1.id)
      |> MapSet.new()

    socket
    |> update(
      :expanded_outline_ids,
      &MapSet.union(
        &1,
        MapSet.new(Enum.map(selected_path ++ visible_reading_chain, fn node -> node.id end))
      )
    )
    |> update(:expanded_comment_ids, fn ids ->
      if selected_node.class == "user", do: MapSet.union(ids, selected_path_ids), else: ids
    end)
    |> assign(
      selected_node_id: selected_node.id,
      node: selected_node,
      share_node: selected_node,
      selected_path: selected_path,
      selected_path_ids: selected_path_ids,
      highlight_node_ids: highlight_node_ids,
      reading_chain: reading_chain,
      visible_reading_chain: visible_reading_chain,
      reading_terminal: reading_terminal,
      next_choices: next_choices,
      compare_context: compare_context,
      compare_branches: compare_branches,
      visible_outline_nodes: visible_outline_nodes,
      selected_focus_outline_nodes: focused_outline_nodes,
      paths_filtered?: paths_filtered?,
      can_choose_path?: can_choose_path?
    )
    |> assign_visible_highlights()
  end

  defp toggle_membership(set, id) do
    if MapSet.member?(set, id), do: MapSet.delete(set, id), else: MapSet.put(set, id)
  end

  defp can_choose_path?(outline_nodes, focused_outline_nodes, selected_node_id) do
    focused_path? =
      Enum.map(focused_outline_nodes, & &1.id) != Enum.map(outline_nodes, & &1.id)

    focused_path? && selected_node_id != "1" && length(focused_outline_nodes) > 1
  end

  defp maybe_scroll_to_reader_node(socket, _previous_node_id, _selected_node, highlight_id)
       when is_binary(highlight_id) and highlight_id != "",
       do: socket

  defp maybe_scroll_to_reader_node(socket, nil, _selected_node, _highlight_id), do: socket
  defp maybe_scroll_to_reader_node(socket, _previous_node_id, nil, _highlight_id), do: socket

  defp maybe_scroll_to_reader_node(socket, previous_node_id, selected_node, _highlight_id) do
    if previous_node_id != selected_node.id do
      push_event(socket, "scroll_to_reader_node", %{id: selected_node.id})
    else
      socket
    end
  end

  defp assign_visible_highlights(socket) do
    highlights = socket.assigns.highlights || []

    visible_highlights =
      if socket.assigns.paths_filtered? do
        path_node_ids = MapSet.new(socket.assigns.path_focus_ids)
        Enum.filter(highlights, &MapSet.member?(path_node_ids, &1.node_id))
      else
        highlights
      end

    assign(socket, :visible_highlights, visible_highlights)
  end

  defp push_highlights(socket) do
    personal = socket.assigns.visible_highlights || []

    highlights = Highlights.with_linked_quote(personal, socket.assigns[:linked_quote])

    push_event(socket, "highlights_loaded", %{
      graph_id: socket.assigns.graph_id,
      highlights: serialize_highlights(highlights)
    })
  end

  defp clear_reader_search(socket) do
    assign(socket,
      show_search_overlay: false,
      search_term: "",
      search_results: [],
      search_result_count: 0,
      search_result_limit: 10,
      reader_search_form: to_form(%{"search_term" => ""})
    )
  end

  defp search_reader_nodes(_graph_id, "", _limit), do: {[], 0}

  defp search_reader_nodes(graph_id, search_term, limit) do
    try do
      graph_id
      |> GraphManager.vertices()
      |> Enum.reduce([], fn vertex_id, acc ->
        case GraphManager.vertex_label(graph_id, vertex_id) do
          %{} = node ->
            if visible_node?(node) do
              case node |> enrich_node() |> NodeSearch.annotate_result(search_term) do
                %{search_rank: rank} = enriched_node ->
                  [{rank, sort_key(enriched_node.id), enriched_node} | acc]

                nil ->
                  acc
              end
            else
              acc
            end

          _ ->
            acc
        end
      end)
      |> Enum.sort_by(fn {rank, sort_id, _node} -> {rank, sort_id} end)
      |> Enum.map(fn {_rank, _sort_id, node} -> node end)
      |> then(fn results -> {Enum.take(results, limit), length(results)} end)
    rescue
      _ -> {[], 0}
    catch
      :exit, _reason -> {[], 0}
    end
  end

  defp maybe_scroll_to_highlight(socket, highlight_id)
       when is_binary(highlight_id) and highlight_id != "" do
    push_event(socket, "scroll_to_highlight", %{id: highlight_id})
  end

  defp maybe_scroll_to_highlight(socket, _highlight_id), do: socket

  defp resolve_target_node(graph_id, %{"node_id" => node_id})
       when is_binary(node_id) and node_id != "" do
    current_selected_node(graph_id, node_id) || default_target_node(graph_id)
  end

  defp resolve_target_node(graph_id, %{"node" => node_id})
       when is_binary(node_id) and node_id != "" do
    current_selected_node(graph_id, node_id) || default_target_node(graph_id)
  end

  defp resolve_target_node(graph_id, _params), do: default_target_node(graph_id)

  defp current_selected_node(_graph_id, nil), do: nil

  defp current_selected_node(graph_id, node_id) do
    node = GraphActions.find_node(graph_id, node_id)

    if visible_node?(node), do: node, else: nil
  end

  defp default_target_node(graph_id) do
    node = GraphManager.best_node(graph_id, nil)

    if visible_node?(node) do
      node
    else
      first_visible_node(graph_id)
    end
  end

  defp first_visible_node(graph_id) do
    {_graph_struct, graph} = GraphManager.get_graph(graph_id)

    graph
    |> ThreadedConv.prepare_conversation()
    |> Enum.find(&visible_node?/1)
  end

  defp build_outline_nodes(graph_id, graph) do
    graph
    |> ThreadedConv.prepare_conversation()
    |> Enum.filter(&visible_node?/1)
    |> Enum.map(fn node ->
      children = list_non_deleted_children(graph_id, node.id)

      %{
        id: node.id,
        indent: Map.get(node, :indent, 0),
        title: display_title(node),
        full_title: display_title(node, max_length: :infinity),
        class: Map.get(node, :class, "default"),
        user: Map.get(node, :user),
        response_level: Map.get(node, :response_level),
        branch?: length(children) > 1
      }
    end)
  end

  defp build_selected_path(graph_id, selected_node) do
    graph_id
    |> GraphManager.path_to_node(selected_node)
    |> Enum.reverse()
    |> Enum.filter(&visible_node?/1)
    |> Enum.map(&GraphActions.find_node(graph_id, &1.id))
    |> Enum.map(&enrich_node/1)
  end

  defp reader_nodes_for_ids(graph_id, ids) do
    ids
    |> Enum.map(&GraphActions.find_node(graph_id, &1))
    |> Enum.filter(&visible_node?/1)
    |> Enum.map(&enrich_node/1)
  end

  defp build_chapter_outline_nodes(outline_nodes, selected_path) do
    outline_rows_for_ids(outline_nodes, Enum.map(selected_path, & &1.id))
  end

  defp outline_rows_for_ids(outline_nodes, ids) do
    rows_by_id = Map.new(outline_nodes, &{&1.id, &1})

    ids
    |> Enum.reduce({[], MapSet.new()}, fn id, {rows, seen} ->
      cond do
        MapSet.member?(seen, id) ->
          {rows, seen}

        row = Map.get(rows_by_id, id) ->
          chapter = row |> Map.put(:indent, 0) |> Map.put(:branch?, false)
          {rows ++ [chapter], MapSet.put(seen, id)}

        true ->
          {rows, seen}
      end
    end)
    |> elem(0)
  end

  defp build_reading_chain(graph_id, selected_node) do
    graph_id
    |> do_build_reading_chain(selected_node, MapSet.new())
    |> Enum.map(&enrich_node/1)
  end

  defp highlight_container_mounted?(node) do
    String.trim(Map.get(node, :body_content, "") || "") != ""
  end

  defp do_build_reading_chain(_graph_id, nil, _visited), do: []

  defp do_build_reading_chain(graph_id, node, visited) do
    if MapSet.member?(visited, node.id) do
      [node]
    else
      visited = MapSet.put(visited, node.id)

      case list_non_deleted_children(graph_id, node.id) do
        [child] ->
          [node | do_build_reading_chain(graph_id, child, visited)]

        _ ->
          [node]
      end
    end
  end

  defp build_next_choices(_graph_id, nil), do: []

  defp build_next_choices(graph_id, node) do
    children = list_non_deleted_children(graph_id, node.id)

    if length(children) > 1 do
      Enum.map(children, fn child ->
        %{
          id: child.id,
          title: display_title(child, max_length: :infinity),
          class: Map.get(child, :class, "default")
        }
      end)
    else
      []
    end
  end

  defp build_compare_state(graph_id, selected_node, selected_path) do
    case nearest_branch_root(graph_id, selected_path) do
      nil ->
        {nil, []}

      branch_root ->
        compare_branches =
          graph_id
          |> list_non_deleted_children(branch_root.id)
          |> Enum.map(fn child ->
            segment = deepest_branch_segment(graph_id, child)
            enriched_segment = Enum.map(segment, &enrich_node/1)
            lead = List.first(enriched_segment)

            %{
              id: child.id,
              lead: lead,
              active?: branch_active?(selected_node, branch_root, enriched_segment)
            }
          end)
          |> Enum.reject(&is_nil(&1.lead))

        if length(compare_branches) > 1 do
          compare_context = %{
            root: enrich_node(branch_root)
          }

          {compare_context, compare_branches}
        else
          {nil, []}
        end
    end
  end

  defp nearest_branch_root(graph_id, selected_path) do
    selected_path
    |> Enum.reverse()
    |> Enum.find(fn node ->
      length(list_non_deleted_children(graph_id, node.id)) > 1
    end)
  end

  defp deepest_branch_segment(graph_id, node) do
    deepest_branch_segment(graph_id, node, MapSet.new())
  end

  defp deepest_branch_segment(_graph_id, nil, _visited), do: []

  defp deepest_branch_segment(graph_id, node, visited) do
    if MapSet.member?(visited, node.id) do
      [node]
    else
      visited = MapSet.put(visited, node.id)

      children =
        graph_id
        |> list_non_deleted_children(node.id)
        |> Enum.reject(&MapSet.member?(visited, &1.id))

      case children do
        [] ->
          [node]

        _ ->
          best_segment =
            children
            |> Enum.map(fn child ->
              segment = deepest_branch_segment(graph_id, child, visited)
              leaf = List.last(segment) || child
              {length(segment), sort_key(leaf.id), segment}
            end)
            |> Enum.max_by(fn {depth, leaf_key, _segment} -> {depth, leaf_key} end)
            |> elem(2)

          [node | best_segment]
      end
    end
  end

  defp branch_active?(selected_node, branch_root, enriched_segment) do
    selected_node.id != branch_root.id and
      Enum.any?(enriched_segment, fn node -> node.id == selected_node.id end)
  end

  defp list_non_deleted_children(graph_id, node_id) do
    graph_id
    |> GraphManager.out_neighbours(node_id)
    |> Enum.map(&GraphActions.find_node(graph_id, &1))
    |> Enum.filter(&visible_node?/1)
    |> Enum.sort_by(&sort_key(&1.id))
  end

  defp enrich_node(node) do
    node
    |> Map.put(:title, display_title(node))
    |> Map.put(:full_title, display_title(node, max_length: :infinity))
    |> Map.put(:body_content, node_body_content(node))
    |> Map.put(:class, Map.get(node, :class, "default"))
  end

  defp visible_node?(nil), do: false
  defp visible_node?(%{deleted: true}), do: false
  defp visible_node?(%{compound: true}), do: false
  defp visible_node?(%{}), do: true
  defp visible_node?(_), do: false

  defp display_title(node, opts \\ []) do
    node
    |> NodeTitleHelper.extract_node_title(opts)
    |> case do
      nil ->
        fallback_title(node)

      title ->
        if String.trim(title) == "" do
          fallback_title(node)
        else
          title
        end
    end
  end

  defp fallback_title(node) do
    "Untitled " <> String.downcase(ColUtils.node_type_label(Map.get(node, :class, "default")))
  end

  defp node_body_content(node) do
    node
    |> then(fn current_node ->
      Map.get(current_node, :content) || Map.get(current_node, "content") || ""
    end)
    |> extract_body_content()
  end

  defp extract_body_content(content) do
    normalized_content =
      content
      |> to_string()
      |> String.replace(~r/\r\n|\r/, "\n")

    [title_line | body_lines] = String.split(normalized_content, "\n")

    rest =
      body_lines
      |> Enum.join("\n")
      |> String.trim_leading()

    case String.split(rest, "\n") do
      [first_line | remaining_lines] ->
        duplicate_heading? =
          String.match?(first_line, ~r/^\s*\#{1,6}\s+\S/) and
            normalized_title_line(first_line) == normalized_title_line(title_line)

        if duplicate_heading? or String.match?(first_line, ~r/^\s*title\b\s*:?\s*/i) do
          Enum.join(remaining_lines, "\n")
        else
          rest
        end

      [] ->
        rest
    end
    |> String.trim()
  end

  defp sanitize_preview_text(content) do
    content
    |> to_string()
    |> String.replace(~r/[#*_`~\[\]\(\)>!\-]/, "")
    |> String.replace(~r/\s+/, " ")
    |> String.trim()
  end

  defp truncate_description(text, limit) do
    if String.length(text) <= limit do
      text
    else
      text
      |> String.slice(0, limit + 1)
      |> String.split()
      |> Enum.drop(-1)
      |> Enum.join(" ")
      |> Kernel.<>("…")
    end
  end

  defp normalized_title_line(line) do
    line
    |> String.replace(~r/^\s*\#{1,6}\s*/, "")
    |> String.replace(~r/^\s*title\s*:?\s*/i, "")
    |> String.trim()
    |> String.downcase()
  end

  defp serialize_highlights(highlights) do
    Enum.map(highlights, fn highlight ->
      %{
        id: highlight.id,
        node_id: highlight.node_id,
        selection_start: highlight.selection_start,
        selection_end: highlight.selection_end,
        selected_text_snapshot: highlight.selected_text_snapshot,
        links:
          Enum.map(highlight.links || [], fn link ->
            %{node_id: link.node_id, link_type: link.link_type}
          end)
      }
    end)
  end

  defp finish_selection_action(socket, %{kind: :share_quote, highlight: highlight}),
    do: {:noreply, assign(socket, show_share_modal: true, selected_share_highlight: highlight)}

  defp finish_selection_action(socket, %{kind: :highlight}), do: {:noreply, socket}

  defp finish_selection_action(socket, %{kind: :comment, node: node}) do
    broadcast_selection_change(socket, "comment", node)

    {:noreply,
     socket
     |> refresh_outline()
     |> update(:new_thought_ids, &List.delete(&1, node.id))
     |> put_flash(:info, "Your thought was added to the discussion.")
     |> navigate_to_node(node.id)}
  end

  defp finish_selection_action(socket, %{kind: :generation} = result) do
    broadcast_selection_change(socket, result.operation, List.last(result.nodes))

    {:noreply,
     socket
     |> refresh_outline()
     |> update(:selection_pending_node_ids, fn ids ->
       Enum.reduce(result.nodes, ids, &MapSet.put(&2, &1.id))
     end)
     |> schedule_pending_refresh()
     |> update(:new_thought_ids, &(&1 -- result.created_node_ids))
     |> put_flash(:info, "#{result.label}…")
     |> navigate_to_node(result.target_node_id)}
  end

  defp broadcast_selection_change(socket, operation, node) do
    action = Dialectic.GridActivity.Actions.for_graph_operation(operation)

    if action do
      Dialectic.GridActivity.record_node_event_async(
        socket.assigns.graph_id,
        socket.assigns.current_user,
        action,
        node
      )
    end

    PubSub.broadcast(Dialectic.PubSub, socket.assigns.graph_topic, {:other_user_change, self()})
  end

  defp navigate_to_node(socket, node_id) do
    case current_selected_node(socket.assigns.graph_id, node_id) do
      nil ->
        put_flash(socket, :error, "Node not found")

      node ->
        push_patch(
          socket,
          to:
            graph_path(
              socket.assigns.graph_struct,
              node.id,
              reader_nav_params(
                socket.assigns.nav_params,
                socket.assigns.path_focus_ids,
                socket.assigns.reader_branch_root
              )
            )
        )
    end
  end

  defp highlight_path(socket, node_id, highlight_id) do
    graph_path(
      socket.assigns.graph_struct,
      node_id,
      socket.assigns.nav_params
      |> reader_nav_params(socket.assigns.path_focus_ids, socket.assigns.reader_branch_root)
      |> Keyword.put(:highlight, highlight_id)
    )
  end

  defp response_level_label("simple"), do: "Simple"
  defp response_level_label("high_school"), do: "Simple"
  defp response_level_label("university"), do: "Expanded"
  defp response_level_label("expert"), do: "In-depth"
  defp response_level_label(_response_level), do: nil

  defp sort_key(id) do
    case Integer.parse(to_string(id)) do
      {int, _rest} -> {0, int}
      :error -> {1, to_string(id)}
    end
  end

  defp response_action_label(%{class: "answer"}), do: "Respond to this answer"
  defp response_action_label(%{class: "question"}), do: "Respond to this question"
  defp response_action_label(%{class: "user"}), do: "Respond to this thought"

  defp response_action_label(%{class: class}) do
    label =
      class
      |> ColUtils.node_type_label()
      |> String.split("/", parts: 2)
      |> List.first()
      |> String.trim()
      |> String.downcase()

    "Respond to this #{label}"
  end

  defp reader_nav_params(nav_params, [], _), do: nav_params

  defp reader_nav_params(nav_params, _, root) when is_binary(root),
    do: Keyword.put(nav_params, :branch, root)

  defp reader_nav_params(nav_params, path_focus_ids, _) do
    Keyword.put(nav_params, :path, List.last(path_focus_ids))
  end

  defp token_params(token) when is_binary(token) and token != "", do: [token: token]
  defp token_params(_token), do: []
end
