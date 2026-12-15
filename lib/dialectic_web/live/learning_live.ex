defmodule DialecticWeb.LearningLive do
  use DialecticWeb, :live_view

  on_mount {DialecticWeb.UserAuth, :ensure_authenticated}

  alias Dialectic.Learning
  alias Dialectic.DbActions.Graphs
  alias Dialectic.Graph.Creator
  alias Dialectic.Learning.CollectionGrid
  alias DialecticWeb.LearningComponents

  @page_size 24

  @impl true
  def mount(params, session, socket) do
    {:ok, _} = Learning.initialize_topics(socket.assigns.current_user)

    {:ok,
     socket
     |> assign(
       page_title: "My Learning",
       noindex: true,
       collection: nil,
       adding?: false,
       editing?: false,
       search: "",
       search_form: to_form(%{"q" => ""}),
       new_grid_form:
         to_form(new_grid_changeset(%{"content" => params["initial_prompt"] || ""}), as: :vertex),
       creating_grid?: false,
       new_grid_requested?: false,
       resume_grid_draft?: params["resume"] == "grid",
       show_new_grid?: false,
       llm_actor_id: session["llm_actor_id"] || "learning:#{socket.id}",
       collection_form: to_form(Learning.change_collection()),
       folder_form: to_form(Learning.change_collection(), as: :folder),
       creating_folder?: false,
       expanded_folders: MapSet.new(),
       folder_count: 0,
       include_subfolders?: false,
       scope_form: to_form(%{"include_subfolders" => false}, as: :scope),
       moving_folder?: false,
       move_options: [],
       move_form: to_form(%{"parent_id" => "root"}, as: :move),
       edit_form: nil,
       saved_kind: "all",
       collection_options: [],
       organise_titles: nil,
       filing_form: nil,
       highlight_form: nil,
       organise_form: to_form(Ecto.Changeset.change(%CollectionGrid{}), as: :membership),
       graph_to_delete: nil,
       more?: false,
       offset: 0
     )
     |> stream_configure(:grids, dom_id: &grid_id/1)
     |> stream(:grids, [])
     |> stream(:topics, [])
     |> stream_configure(:collections, dom_id: &"collection-row-#{&1.id}")
     |> stream(:folders, [])
     |> stream(:breadcrumbs, [])
     |> stream(:collections, []), layout: false}
  end

  @impl true
  def handle_params(params, _url, socket) do
    collection = Learning.get_collection(socket.assigns.current_user, params["collection"])

    if params["collection"] && is_nil(collection) do
      {:noreply,
       socket
       |> put_flash(:error, "Collection not found.")
       |> push_patch(to: ~p"/my/learning")}
    else
      search = String.slice(params["q"] || "", 0, 200)
      sort = if params["sort"] in ["title", "opened"], do: params["sort"], else: "default"

      saved_kind =
        case params["saved"] do
          "unfiled" when is_nil(collection) -> "unfiled"
          kind when kind in ["bookmarks", "highlights"] -> kind
          _ -> "all"
        end

      browse_params = Map.take(params, ~w(collection saved q include_subfolders add sort))

      {:noreply,
       socket
       |> assign(
         collection: collection,
         browse_params: browse_params,
         learning_return_path: ~p"/my/learning?#{browse_params}",
         new_grid_requested?: params["new"] == "true",
         page_title: if(params["new"] == "true", do: "Create a grid", else: "My Learning"),
         include_subfolders?:
           params["include_subfolders"] == "true" and not is_nil(collection) and
             collection.origin == :manual,
         scope_form:
           to_form(%{"include_subfolders" => params["include_subfolders"] == "true"}, as: :scope),
         creating_folder?: false,
         folder_form: to_form(Learning.change_collection(), as: :folder),
         moving_folder?: false,
         sort: sort,
         sort_form: to_form(%{"sort" => sort}),
         saved_kind: saved_kind,
         organise_titles: nil,
         highlight_form: nil,
         adding?: not is_nil(collection) and params["add"] == "true",
         editing?: false,
         edit_form: if(collection, do: to_form(Learning.change_collection(collection))),
         search: search,
         search_form: to_form(%{"q" => search})
       )
       |> refresh_collections(true)
       |> load_grids(true)}
    end
  end

  @impl true
  def handle_event("new_folder", _params, socket),
    do: {:noreply, assign(socket, creating_folder?: true, editing?: false)}

  def handle_event("cancel_folder", _params, socket),
    do: {:noreply, assign(socket, :creating_folder?, false)}

  def handle_event("create_folder", %{"folder" => params}, socket) do
    case socket.assigns.collection &&
           Learning.create_collection(socket.assigns.current_user, params, collection_id(socket)) do
      {:ok, folder} ->
        {:noreply, push_patch(socket, to: filter_path(folder, "all"))}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :folder_form, to_form(changeset, as: :folder))}

      _ ->
        {:noreply, put_flash(socket, :error, "Choose a collection or folder first.")}
    end
  end

  def handle_event("toggle_folder", %{"id" => id}, socket) do
    case Learning.get_collection(socket.assigns.current_user, id) do
      %{origin: :manual, id: id} ->
        expanded = socket.assigns.expanded_folders

        expanded =
          if MapSet.member?(expanded, id),
            do: MapSet.delete(expanded, id),
            else: MapSet.put(expanded, id)

        {:noreply, socket |> assign(:expanded_folders, expanded) |> refresh_collections()}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("toggle_subfolders", %{"scope" => %{"include_subfolders" => value}}, socket) do
    {:noreply,
     push_patch(socket, to: browse_path(socket.assigns, %{"include_subfolders" => value}))}
  end

  def handle_event("move_folder", _params, %{assigns: %{collection: %{origin: :manual}}} = socket) do
    {:noreply,
     assign(socket,
       moving_folder?: true,
       move_form:
         to_form(
           %{
             "parent_id" => socket.assigns.collection.parent_id || "root"
           },
           as: :move
         )
     )}
  end

  def handle_event("move_folder", _params, socket), do: {:noreply, socket}

  def handle_event("cancel_move_folder", _params, socket),
    do: {:noreply, assign(socket, :moving_folder?, false)}

  def handle_event("save_folder_move", %{"move" => %{"parent_id" => parent_id}}, socket) do
    move_folder(socket, collection_id(socket), parent_id)
  end

  def handle_event("drop_folder", %{"collection_id" => id, "parent_id" => parent_id}, socket) do
    move_folder(socket, id, parent_id)
  end

  def handle_event("create_collection", %{"collection" => params}, socket) do
    case Learning.create_collection(socket.assigns.current_user, params) do
      {:ok, collection} ->
        {:noreply,
         socket
         |> assign(:collection_form, to_form(Learning.change_collection()))
         |> push_patch(to: ~p"/my/learning?collection=#{collection.id}")}

      {:error, changeset} ->
        {:noreply, assign(socket, :collection_form, to_form(changeset))}
    end
  end

  def handle_event("edit_collection", _params, socket) do
    {:noreply, assign(socket, editing?: true, creating_folder?: false)}
  end

  def handle_event("cancel_edit", _params, socket) do
    {:noreply, assign(socket, :editing?, false)}
  end

  def handle_event("save_collection", %{"collection" => params}, socket) do
    case Learning.update_collection(socket.assigns.current_user, collection_id(socket), params) do
      {:ok, collection} ->
        {:noreply,
         socket
         |> assign(
           collection: collection,
           editing?: false,
           edit_form: to_form(Learning.change_collection(collection))
         )
         |> refresh_collections()
         |> load_grids(true)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :edit_form, to_form(changeset))}

      {:error, :not_found} ->
        {:noreply, put_flash(socket, :error, "Collection not found.")}
    end
  end

  def handle_event("delete_collection", _params, socket) do
    case Learning.delete_collection(socket.assigns.current_user, collection_id(socket)) do
      {:ok, collection} ->
        {:noreply,
         socket
         |> put_flash(
           :info,
           "#{String.capitalize(group_kind(collection))} deleted. Your grids have been kept."
         )
         |> push_patch(
           to:
             if(collection.parent_id,
               do: ~p"/my/learning?collection=#{collection.parent_id}",
               else: ~p"/my/learning"
             )
         )}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Collection not found.")}
    end
  end

  def handle_event("search", %{"q" => query}, socket) do
    {:noreply,
     push_patch(socket,
       to: browse_path(socket.assigns, %{"q" => String.slice(query, 0, 200)}),
       replace: true
     )}
  end

  def handle_event("sort", %{"sort" => sort}, socket)
      when sort in ["default", "title", "opened"] do
    {:noreply, push_patch(socket, to: browse_path(socket.assigns, %{"sort" => sort}))}
  end

  def handle_event("drop_grid", %{"title" => title, "collection_id" => id}, socket) do
    add_to_collection(socket, id, [title])
  end

  def handle_event("select_grids", %{"selection" => params}, socket) do
    {:noreply,
     assign(socket,
       selected_count: length(selected_titles(params)),
       selection_form: to_form(params, as: :selection)
     )}
  end

  def handle_event("organise_selected", %{"selection" => params}, socket) do
    case selected_titles(params) do
      [] -> {:noreply, socket}
      titles -> {:noreply, prepare_filing(socket, titles)}
    end
  end

  def handle_event("organise_selected", _, socket), do: {:noreply, socket}

  def handle_event("organise_grid", %{"title" => title}, socket) do
    {:noreply, prepare_filing(socket, [title])}
  end

  def handle_event("cancel_organise", _params, socket) do
    {:noreply, assign(socket, :organise_titles, nil)}
  end

  def handle_event("file_grid", %{"membership" => %{"collection_id" => id}}, socket) do
    add_to_collection(socket, id, socket.assigns.organise_titles)
  end

  def handle_event(
        "create_and_file",
        %{"filing" => attrs},
        %{assigns: %{organise_titles: [_ | _] = titles}} = socket
      ) do
    case Learning.create_and_file(socket.assigns.current_user, Map.take(attrs, ["name"]), titles) do
      {:ok, collection} ->
        {:noreply, filed(socket, collection)}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, :filing_form, to_form(changeset, as: :filing))}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "This grid is no longer available.")}
    end
  end

  def handle_event("create_and_file", _, socket), do: {:noreply, socket}

  def handle_event("edit_highlight", %{"id" => id}, socket) do
    case Learning.get_highlight(socket.assigns.current_user, id) do
      nil ->
        {:noreply, put_flash(socket, :error, "Highlight not found.")}

      highlight ->
        {:noreply,
         assign(
           socket,
           :highlight_form,
           to_form(Dialectic.Highlights.change_highlight(highlight))
         )}
    end
  end

  def handle_event("cancel_highlight", _, socket),
    do: {:noreply, assign(socket, :highlight_form, nil)}

  def handle_event("save_highlight", %{"highlight" => %{"note" => note}}, socket) do
    form = socket.assigns.highlight_form

    with %{} = highlight <-
           form && Learning.get_highlight(socket.assigns.current_user, form.data.id),
         {:ok, _} <- Dialectic.Highlights.update_highlight(highlight, %{note: note}) do
      {:noreply,
       socket
       |> assign(:highlight_form, nil)
       |> load_grids(true)
       |> put_flash(:info, "Highlight updated.")}
    else
      {:error, changeset} ->
        {:noreply, assign(socket, :highlight_form, to_form(changeset))}

      _ ->
        {:noreply,
         socket |> assign(:highlight_form, nil) |> put_flash(:error, "Highlight not found.")}
    end
  end

  def handle_event("remove_bookmark", %{"id" => id}, socket) do
    case Learning.remove_bookmark(socket.assigns.current_user, id) do
      {:ok, _} -> {:noreply, socket |> refresh_collections() |> load_grids(true)}
      {:error, _} -> {:noreply, put_flash(socket, :error, "Bookmark not found.")}
    end
  end

  def handle_event("remove_highlight", %{"id" => id}, socket) do
    case Learning.remove_highlight(socket.assigns.current_user, id) do
      {:ok, _} -> {:noreply, socket |> refresh_collections() |> load_grids(true)}
      {:error, _} -> {:noreply, put_flash(socket, :error, "Highlight not found.")}
    end
  end

  def handle_event("show_delete_grid", %{"title" => title}, socket) do
    {:noreply, assign(socket, :graph_to_delete, title)}
  end

  def handle_event("cancel_delete_grid", _params, socket) do
    {:noreply, assign(socket, :graph_to_delete, nil)}
  end

  def handle_event("delete_grid", _params, %{assigns: %{graph_to_delete: nil}} = socket) do
    {:noreply, socket}
  end

  def handle_event("delete_grid", _params, socket) do
    case Graphs.soft_delete_user_graph(
           socket.assigns.graph_to_delete,
           socket.assigns.current_user
         ) do
      {:ok, _} ->
        {:noreply,
         socket
         |> assign(:graph_to_delete, nil)
         |> refresh_collections()
         |> load_grids(true)
         |> put_flash(:info, "Grid deleted.")}

      {:error, _} ->
        {:noreply,
         socket
         |> assign(:graph_to_delete, nil)
         |> put_flash(:error, "You can only delete your own grids.")}
    end
  end

  def handle_event("toggle_visibility", %{"title" => title}, socket) do
    with %{} = graph <- Graphs.get_graph_by_title(title),
         {:ok, _} <- Graphs.toggle_graph_public(graph, socket.assigns.current_user) do
      {:noreply, load_grids(socket, true)}
    else
      _ ->
        {:noreply, put_flash(socket, :error, "You can only change sharing for your own grids.")}
    end
  end

  def handle_event("add_grid", %{"title" => title}, socket) do
    case Learning.add_grid(socket.assigns.current_user, collection_id(socket), title) do
      {:ok, _} ->
        {:noreply,
         socket
         |> put_flash(:info, "Grid filed in #{socket.assigns.collection.name}.")
         |> refresh_collections()
         |> load_grids(true)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "This grid or collection is no longer available.")}
    end
  end

  def handle_event("remove_grid", %{"title" => title}, socket) do
    case Learning.remove_grid(socket.assigns.current_user, collection_id(socket), title) do
      :ok ->
        {:noreply, socket |> refresh_collections() |> load_grids(true)}

      {:error, _} ->
        {:noreply, put_flash(socket, :error, "Collection not found.")}
    end
  end

  def handle_event("load_more", _params, socket) do
    {:noreply, if(socket.assigns.more?, do: load_grids(socket, false), else: socket)}
  end

  defp move_folder(socket, id, parent_id) do
    case Learning.move_collection(socket.assigns.current_user, id, parent_id) do
      {:ok, folder} ->
        socket =
          if socket.assigns.collection && socket.assigns.collection.id == folder.id,
            do: assign(socket, :collection, folder),
            else: socket

        {:noreply,
         socket
         |> assign(:moving_folder?, false)
         |> refresh_collections(true)
         |> load_grids(true)
         |> put_flash(:info, "Folder moved.")}

      {:error, :cycle} ->
        {:noreply,
         put_flash(socket, :error, "A folder cannot be moved inside itself or its subfolders.")}

      {:error, %Ecto.Changeset{}} ->
        {:noreply, put_flash(socket, :error, "A folder with that name already exists there.")}

      _ ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Choose one of your collections or folders as the destination."
         )}
    end
  end

  defp refresh_collections(socket, expand_selected? \\ false) do
    {topics, collections} =
      socket.assigns.current_user
      |> Learning.list_collections()
      |> Enum.split_with(&(&1.origin == :tags))

    all = topics ++ collections
    by_id = Map.new(all, &{&1.id, &1})

    collections =
      Enum.sort_by(collections, fn folder ->
        Enum.map(folder.ancestor_ids ++ [folder.id], &String.downcase(by_id[&1].name))
      end)

    options =
      [{"Collections", collections}, {"Topics", topics}]
      |> Enum.reject(fn {label, _} ->
        label == "Topics" and socket.assigns.saved_kind == "unfiled"
      end)
      |> Enum.reject(fn {_label, items} -> items == [] end)
      |> Enum.map(fn {label, items} -> {label, Enum.map(items, &{&1.path, &1.id})} end)

    selected = Enum.find(all, &(&1.id == collection_id(socket)))
    ancestors = if selected, do: selected.ancestor_ids, else: []

    expanded =
      if expand_selected?,
        do: Enum.reduce(ancestors, socket.assigns.expanded_folders, &MapSet.put(&2, &1)),
        else: socket.assigns.expanded_folders

    children =
      Enum.filter(
        collections,
        &(&1.parent_id == collection_id(socket) and not is_nil(&1.parent_id))
      )

    parent_ids = MapSet.new(collections, & &1.parent_id)

    visible =
      collections
      |> Enum.filter(&Enum.all?(&1.ancestor_ids, fn id -> MapSet.member?(expanded, id) end))
      |> Enum.map(
        &Map.merge(&1, %{
          expanded?: MapSet.member?(expanded, &1.id),
          has_children?: MapSet.member?(parent_ids, &1.id)
        })
      )

    breadcrumbs =
      if selected,
        do: [
          %{id: "root", name: "My Learning"}
          | Enum.map(ancestors ++ [selected.id], &Map.fetch!(by_id, &1))
        ],
        else: []

    destinations =
      Enum.reject(
        collections,
        &(&1.id == collection_id(socket) or collection_id(socket) in &1.ancestor_ids)
      )

    socket
    |> assign(
      collection_options: options,
      expanded_folders: expanded,
      folder_count: length(children),
      move_options: [
        {"Collections (top level)", "root"} | Enum.map(destinations, &{&1.path, &1.id})
      ]
    )
    |> stream(:folders, children, reset: true)
    |> stream(:breadcrumbs, breadcrumbs, reset: true)
    |> stream(:topics, topics, reset: true)
    |> stream(:collections, visible, reset: true)
  end

  defp prepare_filing(socket, titles) do
    assign(socket,
      organise_titles: titles,
      filing_form: to_form(Learning.change_collection(), as: :filing)
    )
  end

  defp selected_titles(params) do
    for {"learning-grid-" <> encoded, "true"} <- params,
        {:ok, title} <- [Base.url_decode64(encoded, padding: false)],
        String.valid?(title),
        do: title
  end

  defp filed(socket, collection) do
    socket
    |> assign(:organise_titles, nil)
    |> refresh_collections()
    |> load_grids(true)
    |> put_flash(:info, "Filed in #{collection.name}.")
  end

  defp add_to_collection(socket, id, titles) do
    case Learning.file_grids(socket.assigns.current_user, id, titles) do
      {:ok, _} ->
        collection = Learning.get_collection(socket.assigns.current_user, id)

        {:noreply, filed(socket, collection)}

      {:error, _} ->
        {:noreply,
         put_flash(
           socket,
           :error,
           "Choose one of your topics or collections and an available grid."
         )}
    end
  end

  @impl true
  def handle_info(
        {:submit_new_grid, _content, _mode},
        %{assigns: %{creating_grid?: true}} = socket
      ) do
    {:noreply, socket}
  end

  def handle_info({:submit_new_grid, content, mode}, socket) do
    changeset = new_grid_changeset(%{"content" => content, "mode" => mode})

    case Ecto.Changeset.apply_action(changeset, :insert) do
      {:ok, %{content: question, mode: mode}} ->
        user = socket.assigns.current_user
        actor_id = socket.assigns.llm_actor_id
        collection_id = collection_id(socket)

        mode =
          %{"high_school" => :high_school, "university" => :university, "expert" => :expert}[mode]

        {:noreply,
         socket
         |> assign(:creating_grid?, true)
         |> start_async(:create_private_grid, fn ->
           case Creator.create(question, user, user.email,
                  is_public: false,
                  mode: mode,
                  actor_id: actor_id
                ) do
             {:ok, title} -> {:ok, title, collection_id}
             error -> error
           end
         end)}

      {:error, _changeset} ->
        {:noreply,
         put_flash(socket, :error, "Please enter a question and choose an answer depth.")}
    end
  end

  @impl true
  def handle_async(:create_private_grid, {:ok, {:ok, title, collection_id}}, socket) do
    case Graphs.get_graph_by_title(title) do
      nil ->
        private_grid_creation_failed(socket)

      graph ->
        {:noreply,
         socket
         |> file_new_grid(collection_id, graph)
         |> push_navigate(
           to: learning_grid_path(graph, filter_path(socket.assigns.collection, "all"))
         )}
    end
  end

  def handle_async(:create_private_grid, _result, socket) do
    private_grid_creation_failed(socket)
  end

  defp private_grid_creation_failed(socket) do
    {:noreply,
     socket
     |> assign(:creating_grid?, false)
     |> put_flash(:error, "Could not finish creating your grid. Please try again.")}
  end

  defp file_new_grid(socket, nil, _graph), do: socket

  defp file_new_grid(socket, collection_id, graph) do
    case Learning.add_grid(socket.assigns.current_user, collection_id, graph.title) do
      {:ok, _membership} ->
        socket

      {:error, _reason} ->
        put_flash(
          socket,
          :error,
          "Your grid was created, but could not be added to that topic or collection. Find it in My Learning."
        )
    end
  end

  defp new_grid_changeset(params) do
    {%{content: "", mode: "high_school"}, %{content: :string, mode: :string}}
    |> Ecto.Changeset.cast(params, [:content, :mode])
    |> Ecto.Changeset.update_change(:content, &String.trim(&1 || ""))
    |> Ecto.Changeset.validate_required([:content, :mode])
    |> Ecto.Changeset.validate_inclusion(:mode, ["high_school", "university", "expert"])
  end

  defp load_grids(%{assigns: %{new_grid_requested?: true}} = socket, _reset?) do
    socket
    |> assign(show_new_grid?: true, recent: nil, more?: false, offset: 0)
    |> stream(:grids, [], reset: true)
  end

  defp load_grids(socket, reset?) do
    offset = if reset?, do: 0, else: socket.assigns.offset

    opts = [
      sort: socket.assigns.sort,
      collection_id: if(socket.assigns.adding?, do: nil, else: collection_id(socket)),
      exclude_collection_id: if(socket.assigns.adding?, do: collection_id(socket)),
      search: socket.assigns.search,
      saved_kind: socket.assigns.saved_kind,
      include_subfolders: socket.assigns.include_subfolders? and not socket.assigns.adding?,
      limit: @page_size + 1,
      offset: offset
    ]

    user = socket.assigns.current_user
    results = Learning.list_grids(user, opts)

    socket =
      if reset? do
        home? =
          is_nil(socket.assigns.collection) and socket.assigns.saved_kind == "all" and
            socket.assigns.search == "" and
            socket.assigns.sort == "default"

        assign(socket,
          selection_form: to_form(%{}, as: :selection),
          selected_count: 0,
          counts: Learning.counts(user, opts),
          recent: if(home? and results != [], do: Learning.recent(user))
        )
      else
        socket
      end

    socket
    |> assign(
      more?: length(results) > @page_size,
      offset: offset + @page_size,
      show_new_grid?:
        reset? and results == [] and socket.assigns.saved_kind == "all" and
          String.trim(socket.assigns.search) == "" and not socket.assigns.adding? and
          socket.assigns.folder_count == 0
    )
    |> stream(:grids, Enum.take(results, @page_size), reset: reset?)
  end

  defp collection_id(%{assigns: %{collection: %{id: id}}}), do: id
  defp collection_id(_socket), do: nil
  defp grid_id(grid), do: "learning-grid-" <> Base.url_encode64(grid.title, padding: false)

  defp remaining_grid_tags(grid) do
    collection_names = MapSet.new(grid.collections, &String.downcase(&1.name))

    Enum.reject(grid.tags || [], fn tag ->
      MapSet.member?(collection_names, String.downcase(tag_label(tag)))
    end)
  end

  defp learning_grid_path(grid, return_path, node \\ nil, params \\ []) do
    graph_path(%{slug: grid.slug}, node, Keyword.put(params, :learning, return_path))
  end

  defp group_kind(%{origin: :tags}), do: "topic"
  defp group_kind(%{parent_id: id}) when not is_nil(id), do: "folder"
  defp group_kind(_collection), do: "collection"

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :empty_message, :string, required: true
  attr :icon, :string, required: true
  attr :items, :any, required: true
  attr :selected, :any, required: true
  attr :saved_kind, :string, required: true

  defp learning_group_list(assigns) do
    ~H"""
    <section aria-labelledby={@id <> "-heading"}>
      <h2
        id={@id <> "-heading"}
        class="mb-1 mt-3 border-t border-line px-2 pt-3 text-sm font-semibold"
      >
        {@title}
      </h2>
      <p class="px-2 pb-1 text-xs leading-relaxed text-muted-content">Grouped from grid tags</p>
      <div id={@id} phx-update="stream" class="space-y-1">
        <p
          id={@id <> "-empty"}
          class="hidden px-2 py-1.5 text-xs leading-relaxed text-muted-content only:block"
        >
          {@empty_message}
        </p>
        <.link
          :for={{id, collection} <- @items}
          id={id}
          patch={filter_path(collection, @saved_kind)}
          data-learning-drop={collection.id}
          aria-current={if(@selected && @selected.id == collection.id, do: "page")}
          class={[
            "flex min-h-11 items-center gap-2 rounded-field px-2 py-1.5 text-sm data-[drag-over=true]:ring-2 data-[drag-over=true]:ring-primary lg:min-h-9",
            if(@selected && @selected.id == collection.id,
              do: "bg-primary/12 font-semibold text-primary",
              else: "text-muted-content hover:bg-base-200 hover:text-base-content"
            )
          ]}
        >
          <.icon name={@icon} class="size-4 shrink-0" />
          <span class="min-w-0 flex-1 wrap-anywhere">{collection.name}</span>
          <span
            aria-label={"#{collection.grid_count} #{if(collection.grid_count == 1, do: "grid", else: "grids")}"}
            class="text-xs tabular-nums"
          >{collection.grid_count}</span>
        </.link>
      </div>
    </section>
    """
  end

  attr :id, :string, required: true
  attr :grid, :map, required: true
  attr :collection, :any, required: true
  attr :adding?, :boolean, required: true
  attr :owner?, :boolean, required: true

  defp grid_management(assigns) do
    ~H"""
    <details
      id={@id <> "-manage"}
      name="learning-grid-management"
      class="daisy-dropdown daisy-dropdown-end shrink-0"
    >
      <summary
        id={@id <> "-manage-toggle"}
        aria-label={"Manage #{@grid.title}"}
        title="Manage grid"
        class="daisy-btn daisy-btn-ghost daisy-btn-sm daisy-btn-square flex min-h-9 min-w-9 list-none text-muted-content focus-visible:outline-2 focus-visible:outline-primary"
      >
        <.icon name="hero-ellipsis-horizontal" class="size-5" />
      </summary>
      <ul class="daisy-dropdown-content daisy-menu mt-1 w-52 max-w-[calc(100vw-2rem)] gap-0.5 rounded-box border border-line bg-base-100 p-1.5 shadow-lg">
        <li>
          <button
            id={@id <> "-organise"}
            type="button"
            phx-click="organise_grid"
            phx-value-title={@grid.title}
          ><.icon name="hero-folder-open" class="size-4" /> Organise</button>
        </li>
        <li :if={@owner?}>
          <.link id={@id <> "-edit"} navigate={graph_editor_path(@grid)}>
            <.icon name="hero-pencil-square" class="size-4" /> Open grid editor
          </.link>
        </li>
        <li :if={@owner?}>
          <button
            id={@id <> "-visibility"}
            type="button"
            phx-click="toggle_visibility"
            phx-value-title={@grid.title}
            data-confirm={
              if(!@grid.is_public,
                do: "Make this grid public? Anyone will be able to view it."
              )
            }
          >
            <.icon
              name={if(@grid.is_public, do: "hero-lock-closed", else: "hero-globe-alt")}
              class="size-4"
            /> {if(@grid.is_public, do: "Make private", else: "Make public")}
          </button>
        </li>
        <li :if={!@adding? && @collection && Enum.any?(@grid.collections, &(&1.id == @collection.id))}>
          <button
            id={@id <> "-remove"}
            type="button"
            phx-click="remove_grid"
            phx-value-title={@grid.title}
            aria-label={"Remove #{@grid.title} from #{@collection.name}"}
          >
            <.icon name="hero-minus-circle" class="size-4" /> Remove from {group_kind(@collection)}
          </button>
        </li>
        <li :if={@owner?}>
          <button
            id={@id <> "-delete"}
            type="button"
            phx-click="show_delete_grid"
            phx-value-title={@grid.title}
            class="text-error"
          ><.icon name="hero-trash" class="size-4" /> Delete grid</button>
        </li>
      </ul>
    </details>
    """
  end

  defp filter_path(collection, kind) do
    kind = if collection && kind == "unfiled", do: "all", else: kind
    params = if collection, do: %{collection: collection.id, saved: kind}, else: %{saved: kind}

    ~p"/my/learning?#{params}"
  end

  defp browse_path(assigns, changes) do
    params =
      assigns.browse_params
      |> Map.merge(changes)
      |> Map.reject(fn {key, value} ->
        value == "" || {key, value} in [{"sort", "default"}, {"include_subfolders", "false"}]
      end)

    ~p"/my/learning?#{params}"
  end

  defp result_label(kind, count) when kind in ["bookmarks", "highlights"] do
    label = if count == 1, do: String.trim_trailing(kind, "s"), else: kind
    "#{count} #{label} in grids matching"
  end

  defp result_label(_, 1), do: "1 grid matching"
  defp result_label(_, count), do: "#{count} grids matching"

  attr :item, :map, required: true
  attr :id, :string, required: true
  attr :label, :string, required: true
  attr :icon, :string, required: true
  attr :return_path, :string, required: true

  defp recent_item(assigns) do
    ~H"""
    <.link
      id={@id}
      navigate={
        learning_grid_path(
          @item,
          @return_path,
          @item.node_id,
          if(@item.highlight, do: [highlight: @item.highlight], else: [])
        )
      }
      class="learning-recent-item group"
    >
      <span class="flex items-center gap-2 text-sm font-semibold text-primary">
        <.icon name={@icon} class="size-4" /> {@label}
        <.icon name="hero-arrow-up-right" class="ms-auto size-4" />
      </span>
      <span class="mt-2 line-clamp-2 font-serif text-xl leading-snug font-medium wrap-anywhere group-hover:underline underline-offset-4">
        {if @item.highlight, do: "“#{@item.text}”", else: @item.text}
      </span>
      <span
        :if={@item.title != @item.text}
        class="mt-2 line-clamp-1 text-sm text-muted-content wrap-anywhere"
      >{@item.title}</span>
    </.link>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <.modal
        :if={@moving_folder?}
        id="learning-move-folder-modal"
        show
        on_cancel={JS.push("cancel_move_folder")}
      >
        <h2 id="learning-move-folder-modal-title" class="text-xl font-semibold">
          Move “{@collection.name}”
        </h2>
        <p id="learning-move-folder-modal-description" class="mt-2 text-sm text-muted-content">
          Choose its new location.
        </p>
        <.form
          for={@move_form}
          id="learning-move-folder-form"
          phx-submit="save_folder_move"
          class="mt-5 space-y-4"
        >
          <.input
            field={@move_form[:parent_id]}
            id="learning-move-folder-parent"
            type="select"
            label="Destination"
            options={@move_options}
          />
          <div class="flex items-center gap-4">
            <button
              id="learning-confirm-folder-move"
              type="submit"
              class="daisy-btn daisy-btn-primary h-auto rounded-md px-4 py-2 font-semibold"
            >Move here</button>
            <button
              id="learning-cancel-folder-move"
              type="button"
              phx-click="cancel_move_folder"
              class="daisy-btn daisy-btn-ghost h-auto text-sm font-semibold text-muted-content"
            >Cancel</button>
          </div>
        </.form>
      </.modal>
      <.modal
        :if={@organise_titles}
        id="learning-organise-modal"
        show
        on_cancel={JS.push("cancel_organise")}
      >
        <h2 id="learning-organise-modal-title" class="text-xl font-semibold">
          {if length(@organise_titles) == 1,
            do: "Organise grid",
            else: "Organise #{length(@organise_titles)} grids"}
        </h2>
        <p
          id="learning-organise-modal-description"
          class="mt-2 max-h-36 overflow-auto wrap-anywhere text-sm text-muted-content"
        >
          {Enum.join(@organise_titles, " · ")}
        </p>
        <.form
          :if={@collection_options != []}
          for={@organise_form}
          id="learning-organise-form"
          phx-submit="file_grid"
          class="mt-5 space-y-4"
        >
          <.input
            field={@organise_form[:collection_id]}
            id="learning-organise-target"
            type="select"
            label="Destination"
            options={@collection_options}
            prompt={
              if @saved_kind == "unfiled",
                do: "Choose a collection or folder",
                else: "Choose a topic, collection or folder"
            }
            required
          />
          <p
            id="learning-filing-hint"
            class="text-sm text-muted-content"
          >
            {if @saved_kind == "unfiled",
              do: "Filing keeps your topics and sharing settings unchanged.",
              else:
                "Within a collection, filing moves the grid to the chosen folder. Other collections, topics and sharing settings stay the same."}
          </p>
          <div class="flex items-center gap-4">
            <button
              id="learning-file-grid"
              type="submit"
              class="daisy-btn daisy-btn-primary h-auto rounded-md px-4 py-2 text-sm font-semibold disabled:opacity-50"
            >{if length(@organise_titles) == 1, do: "File grid", else: "File grids"}</button>
            <button
              id="learning-cancel-organise"
              type="button"
              phx-click="cancel_organise"
              class="daisy-btn daisy-btn-ghost h-auto text-sm font-semibold text-muted-content"
            >Cancel</button>
          </div>
        </.form>
        <details
          id="learning-file-new"
          open={@collection_options == [] || @filing_form.errors != []}
          class="mt-4 border-t border-line pt-3"
        >
          <summary class="cursor-pointer py-2 text-sm font-semibold text-primary">
            Create a new collection
          </summary>
          <.form
            for={@filing_form}
            id="learning-file-new-form"
            phx-submit="create_and_file"
            class="mt-2 space-y-4"
          >
            <.input
              field={@filing_form[:name]}
              id="learning-file-new-name"
              label="Collection name"
              required
              maxlength="80"
              placeholder="e.g. Ideas for my essay"
            />
            <button
              id="learning-file-new-submit"
              type="submit"
              class="daisy-btn daisy-btn-primary"
              phx-disable-with="Filing…"
            >Create and file</button>
          </.form>
        </details>
        <button
          :if={@collection_options == []}
          id="learning-cancel-organise"
          type="button"
          phx-click="cancel_organise"
          class="daisy-btn daisy-btn-ghost mt-2"
        >Cancel</button>
      </.modal>
      <.modal
        :if={@highlight_form}
        id="learning-note-modal"
        show
        on_cancel={JS.push("cancel_highlight")}
      >
        <h2 id="learning-note-modal-title" class="font-serif text-2xl font-semibold">Your note</h2>
        <blockquote
          id="learning-note-modal-description"
          class="my-4 max-h-40 overflow-auto border-s-2 border-warning ps-3 text-sm leading-relaxed wrap-anywhere"
        >
          {@highlight_form.data.selected_text_snapshot}
        </blockquote>
        <.form for={@highlight_form} id="learning-note-form" phx-submit="save_highlight">
          <.input
            id="learning-note-text"
            field={@highlight_form[:note]}
            type="textarea"
            label="What made this worth saving?"
            placeholder="Add a connection, a question or a reminder…"
            rows="4"
          />
          <p class="mt-2 flex items-center gap-2 text-sm text-muted-content">
            <.icon name="hero-lock-closed" class="size-4" /> Only you can see this note.
          </p>
          <div class="mt-5 flex gap-3">
            <button
              id="learning-note-save"
              type="submit"
              class="daisy-btn daisy-btn-primary"
              phx-disable-with="Saving…"
            >Save note</button>
            <button
              id="learning-note-cancel"
              type="button"
              phx-click="cancel_highlight"
              class="daisy-btn daisy-btn-ghost"
            >Cancel</button>
          </div>
        </.form>
      </.modal>
      <.modal
        :if={@graph_to_delete}
        id="learning-delete-modal"
        show
        on_cancel={JS.push("cancel_delete_grid")}
      >
        <h2 id="learning-delete-modal-title" class="text-xl font-semibold">Delete grid?</h2>
        <p id="learning-delete-modal-description" class="mt-3 text-sm leading-6 text-muted-content">
          Delete “{@graph_to_delete}” from your grids and collections?
        </p>
        <div class="mt-5 flex gap-4">
          <button
            id="learning-confirm-delete"
            type="button"
            phx-click="delete_grid"
            class="daisy-btn daisy-btn-error h-auto rounded-md px-4 py-2 text-sm font-semibold"
          >Delete grid</button>
          <button
            id="learning-cancel-delete"
            type="button"
            phx-click="cancel_delete_grid"
            class="daisy-btn daisy-btn-ghost h-auto text-sm font-semibold"
          >Cancel</button>
        </div>
      </.modal>
      <div id="learning-workspace" class="min-h-screen bg-base-300 text-base-content">
        <div id="learning-drag-controller" phx-hook="LearningDrag" phx-update="ignore"></div>
        <div class="mx-auto w-full max-w-6xl px-4 py-4 sm:px-6 sm:py-6">
          <header
            id="learning-header"
            class="flex flex-wrap items-center justify-between gap-x-3 gap-y-2 border-b border-line pb-4"
          >
            <div>
              <h1
                id="learning-title"
                class="font-serif text-3xl font-semibold tracking-tight sm:text-4xl"
              >
                My Learning
              </h1>
              <p class="mt-1 text-sm text-muted-content">
                Your questions, saved passages and notes in one place.
              </p>
            </div>
            <div class="flex flex-wrap items-center gap-2">
              <button
                id="learning-browse-toggle"
                type="button"
                aria-controls="learning-sidebar"
                aria-expanded="false"
                aria-haspopup="dialog"
                class="daisy-btn daisy-btn-outline daisy-btn-sm min-h-10 lg:hidden"
              >
                <.icon name="hero-folder" class="size-4" /> Browse
              </button>
              <.link
                :if={!@show_new_grid?}
                id="learning-new-grid-tab"
                patch={browse_path(assigns, %{"new" => "true"})}
                class="daisy-btn daisy-btn-sm daisy-btn-primary min-h-10"
              >
                <.icon name="hero-plus" class="size-4" /> Create a grid
              </.link>
              <.link
                :if={@new_grid_requested? && !@creating_grid?}
                id="learning-cancel-grid"
                patch={@learning_return_path}
                class="daisy-btn daisy-btn-sm daisy-btn-ghost min-h-10 text-muted-content hover:text-base-content"
              >
                <.icon name="hero-arrow-left" class="size-4" />
                {if @collection, do: "Back to #{group_kind(@collection)}", else: "Back to library"}
              </.link>
            </div>
          </header>

          <div class="mt-4 grid items-start gap-3 lg:grid-cols-[14rem_minmax(0,1fr)] lg:gap-5">
            <LearningComponents.sidebar>
              <nav aria-label="Topics and collections">
                <.link
                  id="learning-all-grids"
                  patch={~p"/my/learning"}
                  aria-current={if(is_nil(@collection), do: "page")}
                  class={[
                    "flex min-h-11 items-center gap-2 rounded-field px-2 py-1.5 text-sm font-semibold lg:min-h-9",
                    if(is_nil(@collection),
                      do: "bg-primary/12 text-primary",
                      else: "text-muted-content hover:bg-base-200 hover:text-base-content"
                    )
                  ]}
                >
                  <.icon name="hero-squares-2x2" class="size-4" /> My library
                </.link>
                <LearningComponents.folder_tree
                  items={@streams.collections}
                  selected={@collection}
                  saved_kind={if @saved_kind == "unfiled", do: "all", else: @saved_kind}
                >
                  <details
                    id="learning-create-panel"
                    class="daisy-collapse group mt-2 rounded-field border border-line bg-base-200"
                  >
                    <summary class="daisy-collapse-title flex min-h-10 list-none items-center gap-2 px-2 py-1.5 text-sm font-semibold text-primary">
                      <.icon name="hero-plus" class="size-4 shrink-0" /> New collection
                      <.icon
                        name="hero-chevron-down"
                        class="ms-auto size-3.5 shrink-0 group-open:rotate-180"
                      />
                    </summary>
                    <div class="daisy-collapse-content px-2">
                      <.form
                        for={@collection_form}
                        id="learning-create-collection"
                        phx-submit="create_collection"
                        class="space-y-3"
                      >
                        <.input
                          field={@collection_form[:name]}
                          id="learning-collection-name"
                          label="Collection name"
                          placeholder="e.g. Economics"
                          required
                          maxlength="80"
                        />
                        <.input
                          field={@collection_form[:description]}
                          id="learning-collection-description"
                          type="textarea"
                          label="Description (optional)"
                          maxlength="500"
                        />
                        <button
                          id="learning-create-submit"
                          type="submit"
                          phx-disable-with="Creating…"
                          class="daisy-btn daisy-btn-primary daisy-btn-sm"
                        >Create collection</button>
                      </.form>
                    </div>
                  </details>
                </LearningComponents.folder_tree>
                <.learning_group_list
                  id="learning-topics"
                  title="Topics"
                  empty_message="Topics appear when your grids have tags."
                  icon="hero-tag"
                  items={@streams.topics}
                  selected={@collection}
                  saved_kind={@saved_kind}
                />
              </nav>
              <ul class="daisy-menu w-full gap-0.5 border-t border-line px-0 pt-2 pb-0">
                <li>
                  <.link id="learning-activity-link" navigate={~p"/activity"}>
                    <.icon name="hero-bell" class="size-4" /> Activity
                  </.link>
                </li>
                <li>
                  <.link id="learning-settings-link" navigate={~p"/users/settings"}>
                    <.icon name="hero-cog-6-tooth" class="size-4" /> Settings
                  </.link>
                </li>
              </ul>
            </LearningComponents.sidebar>

            <section id="learning-content" class="min-w-0">
              <nav :if={@collection} aria-label="Folder location" class="mb-2">
                <ol
                  id="learning-breadcrumbs"
                  phx-update="stream"
                  class="flex flex-wrap items-center gap-2 text-sm text-primary"
                >
                  <li
                    :for={{id, folder} <- @streams.breadcrumbs}
                    id={id}
                    class="inline-flex items-center gap-2"
                  >
                    <.icon :if={folder.id != "root"} name="hero-chevron-right" class="h-3 w-3" />
                    <.link
                      patch={
                        if(folder.id == "root",
                          do: ~p"/my/learning",
                          else: filter_path(folder, @saved_kind)
                        )
                      }
                      aria-current={if(folder.id == @collection.id, do: "page")}
                    >{folder.name}</.link>
                  </li>
                </ol>
              </nav>
              <div
                :if={@collection && !@new_grid_requested?}
                class="mb-3 flex flex-wrap items-start justify-between gap-3"
              >
                <div>
                  <h2
                    id="learning-section-title"
                    class="font-serif text-2xl font-semibold wrap-anywhere"
                  >
                    {@collection.name}
                  </h2>
                  <p
                    id="learning-collection-origin"
                    data-origin={@collection.origin}
                    class="daisy-badge daisy-badge-ghost daisy-badge-sm mt-1 text-muted-content"
                  >
                    {if(@collection.origin == :tags,
                      do: "Topic · From your grid tags",
                      else: String.capitalize(group_kind(@collection))
                    )}
                  </p>
                  <p
                    :if={@collection.description}
                    id="learning-collection-summary"
                    class="mt-2 max-w-2xl whitespace-pre-line text-sm leading-6 text-muted-content"
                  >
                    {@collection.description}
                  </p>
                </div>
                <div class="flex flex-wrap gap-2">
                  <.link
                    :if={!@adding?}
                    id="learning-add-existing"
                    patch={~p"/my/learning?collection=#{@collection.id}&add=true"}
                    class="daisy-btn daisy-btn-soft daisy-btn-primary daisy-btn-sm"
                  >Add existing grids</.link>
                  <.link
                    :if={@adding?}
                    id="learning-done-adding"
                    patch={~p"/my/learning?collection=#{@collection.id}"}
                    class="daisy-btn daisy-btn-soft daisy-btn-primary daisy-btn-sm"
                  >Done</.link>
                  <button
                    class="daisy-btn daisy-btn-ghost daisy-btn-sm"
                    id="learning-edit-button"
                    type="button"
                    phx-click="edit_collection"
                  >Edit {group_kind(@collection)}</button>
                  <button
                    :if={@collection.origin == :manual}
                    class="daisy-btn daisy-btn-ghost daisy-btn-sm"
                    id="learning-new-folder"
                    type="button"
                    phx-click="new_folder"
                  >New folder</button>
                </div>
              </div>

              <div class="flex flex-col gap-3">
                <nav
                  :if={!@adding? && !@new_grid_requested?}
                  id="learning-content-filters"
                  aria-label="Learning content"
                  class="learning-filters"
                >
                  <.link
                    :for={
                      {kind, label, icon} <- [
                        {"all", "Grids", "hero-squares-2x2"},
                        {"bookmarks", "Bookmarks", "hero-bookmark"},
                        {"highlights", "Highlights", "hero-pencil-square"},
                        {"unfiled", "Unfiled", "hero-inbox"}
                      ]
                    }
                    :if={kind != "unfiled" || is_nil(@collection)}
                    id={"learning-filter-#{kind}"}
                    patch={browse_path(assigns, %{"saved" => kind})}
                    aria-current={if(@saved_kind == kind and !@show_new_grid?, do: "page")}
                  >
                    <.icon name={icon} class="size-4 shrink-0" />
                    {label}
                    <span id={"learning-count-#{kind}"} class="text-xs tabular-nums">{@counts[kind]}</span>
                  </.link>
                </nav>
                <div :if={!@show_new_grid?} class="flex flex-wrap items-center gap-2">
                  <.form
                    for={@search_form}
                    id="learning-search"
                    role="search"
                    aria-label="Search learning content"
                    phx-change="search"
                    phx-submit="search"
                    class="relative min-w-[min(100%,14rem)] flex-1"
                  >
                    <.icon
                      name="hero-magnifying-glass"
                      class="pointer-events-none absolute inset-s-3 top-1/2 z-10 size-4 -translate-y-1/2 text-muted-content"
                    />
                    <.input
                      field={@search_form[:q]}
                      id="learning-search-input"
                      type="search"
                      aria-label={
                        if(@collection, do: "Search #{@collection.name}", else: "Search My Learning")
                      }
                      placeholder={
                        if(@collection,
                          do: "Search this #{group_kind(@collection)}",
                          else: "Search grids, passages and notes…"
                        )
                      }
                      phx-debounce="300"
                      maxlength="200"
                      class="daisy-input min-h-10 w-full ps-9 text-base placeholder:text-muted-content sm:text-sm"
                    />
                  </.form>
                  <.form for={@sort_form} id="learning-sort" phx-change="sort" phx-submit="sort">
                    <.input
                      field={@sort_form[:sort]}
                      type="select"
                      aria-label="Sort grids"
                      id="learning-order"
                      options={[
                        {if(@saved_kind in ["bookmarks", "highlights"],
                           do: "Recently saved",
                           else: "Newest first"
                         ), "default"},
                        {"Last opened", "opened"},
                        {"Title A–Z", "title"}
                      ]}
                      class="daisy-select min-h-10 w-auto bg-base-100 text-base sm:text-sm"
                    />
                  </.form>
                </div>
                <div
                  :if={@search != "" && !@show_new_grid?}
                  class="flex flex-wrap items-center gap-2 text-sm"
                >
                  <span role="status" class="wrap-anywhere">{result_label(
                    @saved_kind,
                    @counts[@saved_kind]
                  )} “{@search}”</span>
                  <.link
                    id="learning-clear-search"
                    patch={browse_path(assigns, %{"q" => ""})}
                    class="font-semibold text-primary hover:underline"
                  >Clear search</.link>
                </div>
                <p
                  :if={@saved_kind == "unfiled" && !@show_new_grid?}
                  id="learning-unfiled-hint"
                  class="text-sm text-muted-content"
                >
                  These grids aren’t in a collection or folder yet. Filing them keeps their topics intact.
                </p>
              </div>

              <section
                :if={@recent && (@recent.reading || @recent.saved)}
                id="learning-recent"
                aria-label="Recent work"
                class="mt-4 grid gap-3 sm:grid-flow-col sm:auto-cols-fr"
              >
                <.recent_item
                  :if={@recent.reading}
                  id="learning-resume"
                  item={@recent.reading}
                  label="Continue reading"
                  icon="hero-book-open"
                  return_path={@learning_return_path}
                />
                <.recent_item
                  :if={@recent.saved}
                  id="learning-revisit"
                  item={@recent.saved}
                  label={
                    if @recent.saved.highlight,
                      do: "Recently highlighted",
                      else: "Recently bookmarked"
                  }
                  icon={if @recent.saved.highlight, do: "hero-pencil-square", else: "hero-bookmark"}
                  return_path={@learning_return_path}
                />
              </section>

              <.form
                :if={@creating_folder? && @collection && @collection.origin == :manual}
                for={@folder_form}
                id="learning-create-folder"
                phx-submit="create_folder"
                phx-mounted={JS.focus(to: "#learning-folder-name")}
                class="mt-3 space-y-3 rounded-box border border-line bg-base-100 p-4"
              >
                <.input
                  field={@folder_form[:name]}
                  id="learning-folder-name"
                  label="Folder name"
                  placeholder="e.g. Macroeconomics"
                  required
                  maxlength="80"
                />
                <div class="flex items-center gap-4">
                  <button
                    id="learning-create-folder-submit"
                    type="submit"
                    class="daisy-btn daisy-btn-primary h-auto rounded-md px-4 py-2 font-semibold"
                  >Create folder</button>
                  <button
                    class="daisy-btn daisy-btn-ghost daisy-btn-sm"
                    id="learning-cancel-folder"
                    type="button"
                    phx-click={JS.push("cancel_folder") |> JS.focus(to: "#learning-new-folder")}
                  >Cancel</button>
                </div>
              </.form>

              <div
                :if={@folder_count > 0 && !@adding? && !@new_grid_requested? && @search == ""}
                class="mt-4"
              >
                <h3 class="mb-2 text-sm font-semibold">Folders</h3>
                <div id="learning-folders" phx-update="stream" class="grid gap-2 sm:grid-cols-2">
                  <.link
                    :for={{id, folder} <- @streams.folders}
                    id={id}
                    patch={filter_path(folder, @saved_kind)}
                    draggable="true"
                    data-learning-folder-drag={folder.id}
                    data-learning-folder-drop={folder.id}
                    data-learning-drop={folder.id}
                    class="daisy-card flex-row items-center gap-2 rounded-field border border-line bg-base-100 px-3 py-2.5 text-sm font-semibold wrap-anywhere hover:border-primary/50 hover:bg-primary/12 data-[drag-over=true]:ring-2 data-[drag-over=true]:ring-primary"
                  >
                    <.icon name="hero-folder" class="size-4 shrink-0 text-primary" />
                    <span class="min-w-0">{folder.name}</span>
                  </.link>
                </div>
              </div>

              <div
                :if={@show_new_grid?}
                hidden={@creating_folder? || @editing?}
                id="learning-create-grid"
                phx-mounted={
                  if @new_grid_requested?, do: JS.focus(to: "#learning-new-grid-form-title")
                }
                class={[
                  "w-full max-w-3xl rounded-box border border-line bg-base-100 p-4 sm:p-6",
                  !@new_grid_requested? && "mt-3"
                ]}
              >
                <.live_component
                  module={DialecticWeb.NewGridForm}
                  id="learning-new-grid-form"
                  form={@new_grid_form}
                  label="Create a grid"
                  context={@collection && "Save in #{group_kind(@collection)} “#{@collection.name}”"}
                  busy={@creating_grid?}
                  placeholder="e.g. Why do cities stay warmer at night?"
                  resume_draft={@resume_grid_draft?}
                />
              </div>

              <.form
                :if={@editing? && @edit_form}
                for={@edit_form}
                id="learning-edit-collection"
                phx-submit="save_collection"
                phx-mounted={JS.focus(to: "#learning-edit-name")}
                class="mt-3 space-y-3 rounded-box border border-line bg-base-100 p-4"
              >
                <.input
                  field={@edit_form[:name]}
                  id="learning-edit-name"
                  label={"#{String.capitalize(group_kind(@collection))} name"}
                  required
                  maxlength="80"
                />
                <.input
                  field={@edit_form[:description]}
                  id="learning-edit-description"
                  type="textarea"
                  label="Description (optional)"
                  maxlength="500"
                />
                <div class="flex flex-wrap items-center gap-4 text-sm font-semibold">
                  <button
                    id="learning-save-collection"
                    type="submit"
                    class="daisy-btn daisy-btn-primary h-auto rounded-md px-4 py-2"
                  >Save changes</button>
                  <button
                    class="daisy-btn daisy-btn-ghost daisy-btn-sm"
                    id="learning-cancel-edit"
                    type="button"
                    phx-click={JS.push("cancel_edit") |> JS.focus(to: "#learning-edit-button")}
                  >Cancel</button>
                  <button
                    :if={@collection.origin == :manual}
                    id="learning-move-folder"
                    type="button"
                    phx-click="move_folder"
                    class="daisy-btn daisy-btn-ghost h-auto text-primary"
                  >Move {group_kind(@collection)}</button>
                  <button
                    id="learning-delete-collection"
                    type="button"
                    phx-click="delete_collection"
                    data-confirm={"Delete this #{group_kind(@collection)} and any subfolders? Your grids will be kept."}
                    class="daisy-btn daisy-btn-ghost h-auto text-error"
                  >Delete {group_kind(@collection)}</button>
                </div>
              </.form>

              <div :if={!@show_new_grid?} id="learning-grid-browser">
                <h2 :if={is_nil(@collection)} class="sr-only">
                  {if(@saved_kind == "all", do: "Grids", else: String.capitalize(@saved_kind))}
                </h2>
                <.form
                  :if={
                    @collection && @collection.origin == :manual && !@adding? &&
                      (@folder_count > 0 || @include_subfolders?)
                  }
                  for={@scope_form}
                  id="learning-subfolder-scope"
                  phx-change="toggle_subfolders"
                  class="mt-3"
                >
                  <.input
                    field={@scope_form[:include_subfolders]}
                    id="learning-include-subfolders"
                    type="checkbox"
                    label="Include subfolders"
                  />
                </.form>
                <p
                  :if={@adding?}
                  id="learning-adding-note"
                  class="daisy-alert daisy-alert-soft daisy-alert-info mt-3 px-3 py-2 text-sm"
                >
                  Choose grids to add to {@collection.name}. A grid can belong to multiple topics and collections.
                </p>
                <.form
                  for={@selection_form}
                  id="learning-selection"
                  phx-change={if @saved_kind == "unfiled", do: "select_grids"}
                  phx-submit="organise_selected"
                >
                  <div
                    :if={@saved_kind == "unfiled" && @counts["unfiled"] > 0}
                    id="learning-batch-actions"
                    class="sticky top-14 z-10 mt-2 flex flex-wrap items-center justify-between gap-2 border-b border-line bg-base-300 py-2"
                  >
                    <span role="status" class="text-sm font-medium">{if @selected_count > 0,
                      do: "#{@selected_count} selected",
                      else: "Select grids to file together"}</span>
                    <button
                      id="learning-organise-selected"
                      type="submit"
                      disabled={@selected_count == 0}
                      class="daisy-btn daisy-btn-primary daisy-btn-sm min-h-9"
                    >
                      <.icon name="hero-folder-plus" class="size-4" /> Organise selected
                    </button>
                  </div>
                  <div
                    id="learning-grids"
                    phx-update="stream"
                    class="mt-4 divide-y divide-line rounded-box border border-line bg-base-100"
                  >
                    <div id="learning-no-grids" class="hidden px-4 py-8 text-center only:block">
                      <%= cond do %>
                        <% @search != "" -> %>
                          <h3 class="text-lg font-semibold">No matching grids</h3>
                          <p class="mt-2 text-sm leading-6 text-muted-content">
                            Try a different title, topic or phrase from an answer or highlight.
                          </p>
                        <% @adding? -> %>
                          <h3 class="text-lg font-semibold">No more grids to add</h3>
                          <p class="mt-2 text-sm leading-6 text-muted-content">
                            Create a new grid, or bookmark a community grid to find it here.
                          </p>
                        <% @saved_kind == "unfiled" -> %>
                          <h3 id="learning-filed-empty" class="text-lg font-semibold">
                            Nothing left to file
                          </h3>
                          <.link
                            patch={~p"/my/learning"}
                            class="mt-3 inline-block text-sm font-semibold text-primary hover:underline"
                          >Back to my library</.link>
                        <% @saved_kind != "all" -> %>
                          <h3 class="text-lg font-semibold">No {@saved_kind} here yet</h3>
                          <p class="mt-2 text-sm leading-6 text-muted-content">
                            {if(@saved_kind == "bookmarks",
                              do: "Open a grid and bookmark an answer to find it here.",
                              else: "Select a passage in a grid and highlight it to find it here."
                            )}
                          </p>
                        <% @folder_count > 0 && !@include_subfolders? -> %>
                          <h3 id="learning-folder-empty-title" class="text-lg font-semibold">
                            Browse a folder above
                          </h3>
                          <p class="mt-2 text-sm leading-6 text-muted-content">
                            Select Include subfolders to see their grids together.
                          </p>
                        <% @collection -> %>
                          <h3 class="text-lg font-semibold">
                            No grids in this {group_kind(@collection)}
                          </h3>
                          <p class="mt-2 text-sm leading-6 text-muted-content">
                            Add an existing grid or start a new one on this subject.
                          </p>
                        <% true -> %>
                          <h3 class="text-lg font-semibold">No grids yet</h3>
                          <p class="mt-2 text-sm leading-6 text-muted-content">
                            Create a grid or bookmark an answer in a <.link
                              navigate={~p"/community"}
                              class="font-medium text-primary underline underline-offset-4"
                            >community grid</.link>.
                          </p>
                      <% end %>
                    </div>
                    <article
                      :for={{id, grid} <- @streams.grids}
                      id={id}
                      class="block px-4 py-4 first-of-type:rounded-t-box last-of-type:rounded-b-box hover:bg-base-200/40 sm:px-5"
                    >
                      <div class="flex items-start gap-2">
                        <div
                          :if={@saved_kind == "unfiled"}
                          class="mt-1 me-1 [&_label]:cursor-pointer [&_label]:p-1"
                        >
                          <.input
                            type="checkbox"
                            id={id <> "-select"}
                            field={@selection_form[id]}
                            aria-label={"Select #{grid.title}"}
                          />
                        </div>
                        <div class="min-w-0 flex-1 pt-1">
                          <div class="flex flex-wrap items-baseline gap-x-2 gap-y-1">
                            <h3 class="min-w-0 font-serif text-lg leading-snug font-medium wrap-anywhere sm:text-xl">
                              <.link
                                id={id <> "-open"}
                                navigate={learning_grid_path(grid, @learning_return_path)}
                                class="hover:text-primary focus-visible:rounded-sm focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
                              >{grid.title}</.link>
                            </h3>
                            <span
                              id={id <> "-access"}
                              role="img"
                              aria-label={if(grid.is_public, do: "Public grid", else: "Private grid")}
                              class="inline-flex items-center gap-1 text-xs text-muted-content"
                            >
                              <.icon
                                name={
                                  if(grid.is_public, do: "hero-globe-alt", else: "hero-lock-closed")
                                }
                                class="size-3.5"
                              />
                              <span>{if(grid.is_public, do: "Public", else: "Private")}</span>
                            </span>
                          </div>
                          <div
                            :if={grid.collections != [] || grid.tags not in [nil, []]}
                            id={id <> "-metadata"}
                            class="mt-1.5 flex flex-wrap items-center gap-x-1.5 gap-y-1 text-xs text-muted-content"
                          >
                            <.link
                              :for={collection <- grid.collections}
                              id={id <> "-topic-#{collection.id}"}
                              patch={filter_path(collection, @saved_kind)}
                              class={[
                                "inline-flex min-h-6 max-w-full items-center gap-1 rounded-md px-1.5 py-0.5 font-medium wrap-anywhere hover:underline",
                                if(collection.origin == :manual,
                                  do: "bg-primary/10 text-primary",
                                  else: "bg-base-200"
                                )
                              ]}
                            ><.icon
                              name={
                                if collection.origin == :manual, do: "hero-folder", else: "hero-tag"
                              }
                              class="size-3.5 shrink-0"
                            />{collection.path}</.link>
                            <span
                              :for={tag <- remaining_grid_tags(grid)}
                              data-grid-tag
                              class="daisy-badge daisy-badge-ghost daisy-badge-sm h-auto min-h-6 max-w-full py-0.5 wrap-anywhere whitespace-normal"
                            >{tag_label(tag)}</span>
                          </div>
                          <.link
                            :if={grid.last_node_id && !@adding? && @saved_kind in ["all", "unfiled"]}
                            id={id <> "-continue"}
                            navigate={
                              learning_grid_path(grid, @learning_return_path, grid.last_node_id)
                            }
                            class="mt-1 inline-flex min-h-7 items-center gap-1.5 text-sm font-medium text-primary hover:underline"
                          >
                            <.icon name="hero-book-open" class="size-4" /> Continue reading
                          </.link>
                        </div>
                        <button
                          :if={!@adding?}
                          id={id <> "-drag"}
                          type="button"
                          draggable="true"
                          data-learning-drag
                          data-grid-title={grid.title}
                          phx-click="organise_grid"
                          phx-value-title={grid.title}
                          aria-label={"Organise #{grid.title}"}
                          title="Drag to a topic or collection, or click to organise"
                          class="daisy-btn daisy-btn-ghost daisy-btn-sm min-h-9 min-w-9 shrink-0 px-2 cursor-grab text-muted-content hover:text-primary active:cursor-grabbing"
                        >
                          <.icon name="hero-folder-plus" class="size-4" />
                          <span class="hidden sm:inline">Organise</span>
                        </button>
                        <.grid_management
                          id={id}
                          grid={grid}
                          collection={@collection}
                          adding?={@adding?}
                          owner?={grid.user_id == @current_user.id}
                        />
                      </div>
                      <button
                        :if={@adding?}
                        id={id <> "-add"}
                        type="button"
                        phx-click="add_grid"
                        phx-value-title={grid.title}
                        class="daisy-btn daisy-btn-soft daisy-btn-primary daisy-btn-sm mt-2 h-auto max-w-full py-1.5 whitespace-normal"
                      >Add to {@collection.name}</button>

                      <div
                        :if={grid.search_matches != []}
                        id={id <> "-matches"}
                        class="mt-2 space-y-2"
                      >
                        <.link
                          :for={{match, index} <- Enum.with_index(grid.search_matches)}
                          id={id <> "-match-#{index}"}
                          navigate={
                            learning_grid_path(
                              grid,
                              @learning_return_path,
                              match.node_id,
                              if(match.highlight_id, do: [highlight: match.highlight_id], else: [])
                            )
                          }
                          class="block rounded-field border-s-2 border-primary/40 bg-base-200 px-3 py-2 text-sm wrap-anywhere hover:border-primary"
                        >
                          <span class="font-semibold text-primary">{match.label}</span>
                          <p class="mt-1">{match.preview}</p>
                        </.link>
                      </div>

                      <details
                        :if={
                          (@saved_kind != "highlights" && grid.bookmarks != []) ||
                            (@saved_kind != "bookmarks" && grid.highlights != [])
                        }
                        id={id <> "-saved"}
                        open={@saved_kind in ["bookmarks", "highlights"]}
                        class="daisy-collapse group mt-2 rounded-field border border-line bg-base-200"
                      >
                        <summary class="daisy-collapse-title flex min-h-9 list-none items-center justify-between gap-2 px-3 py-1.5 text-sm font-semibold">
                          <span class="flex flex-wrap items-center gap-x-3 gap-y-1">
                            <span
                              :if={@saved_kind != "highlights" && grid.bookmarks != []}
                              class="inline-flex items-center gap-1.5"
                            >
                              <.icon name="hero-bookmark" class="size-3.5 text-primary" />
                              {length(grid.bookmarks)} {if(length(grid.bookmarks) == 1,
                                do: "bookmark",
                                else: "bookmarks"
                              )}
                            </span>
                            <span
                              :if={@saved_kind != "bookmarks" && grid.highlights != []}
                              class="inline-flex items-center gap-1.5"
                            >
                              <.icon name="hero-pencil-square" class="size-3.5 text-warning" />
                              {length(grid.highlights)} {if(length(grid.highlights) == 1,
                                do: "highlight",
                                else: "highlights"
                              )}
                            </span>
                          </span>
                          <.icon
                            name="hero-chevron-down"
                            class="size-3.5 shrink-0 text-muted-content group-open:rotate-180"
                          />
                        </summary>
                        <div class="daisy-collapse-content space-y-3 border-t border-line px-3 pt-3">
                          <section
                            :if={@saved_kind != "highlights" && grid.bookmarks != []}
                            aria-label="Bookmarks"
                            class="space-y-3"
                          >
                            <div
                              :for={bookmark <- grid.bookmarks}
                              id={"learning-bookmark-#{bookmark.id}"}
                              class="flex items-start justify-between gap-3"
                            >
                              <.link
                                id={"learning-bookmark-#{bookmark.id}-open"}
                                navigate={
                                  learning_grid_path(grid, @learning_return_path, bookmark.node_id)
                                }
                                class="inline-flex items-start gap-2 text-sm font-semibold text-primary"
                              >
                                <.icon name="hero-bookmark" class="mt-0.5 h-4 w-4 shrink-0" /> {bookmark.title}
                              </.link>
                              <button
                                id={"learning-bookmark-#{bookmark.id}-remove"}
                                type="button"
                                phx-click="remove_bookmark"
                                phx-value-id={bookmark.id}
                                aria-label={"Remove bookmark: #{bookmark.title}"}
                                class="daisy-btn daisy-btn-ghost daisy-btn-xs min-h-9 shrink-0 text-muted-content hover:text-error"
                              >Remove</button>
                            </div>
                          </section>
                          <section
                            :if={@saved_kind != "bookmarks" && grid.highlights != []}
                            aria-label="Highlights"
                            class="space-y-3"
                          >
                            <div
                              :for={highlight <- grid.highlights}
                              id={"learning-highlight-#{highlight.id}"}
                              class="rounded-e-field border-s-2 border-warning/70 bg-warning/10 px-3 py-2"
                            >
                              <.link
                                id={"learning-highlight-#{highlight.id}-open"}
                                aria-label={"Open highlight: #{String.slice(highlight.selected_text_snapshot || "", 0, 120)}"}
                                navigate={
                                  learning_grid_path(grid, @learning_return_path, highlight.node_id,
                                    highlight: highlight.id
                                  )
                                }
                                class="block text-sm leading-relaxed wrap-anywhere hover:text-primary"
                              >
                                <blockquote>{highlight.selected_text_snapshot}</blockquote>
                              </.link>
                              <p
                                :if={highlight.note && highlight.note != ""}
                                id={"learning-highlight-#{highlight.id}-note"}
                                class="mt-2 text-sm whitespace-pre-wrap wrap-anywhere"
                              >
                                <span class="me-1.5 font-semibold text-primary">Your note</span>{highlight.note}
                              </p>
                              <button
                                type="button"
                                id={"learning-highlight-#{highlight.id}-edit"}
                                phx-click="edit_highlight"
                                phx-value-id={highlight.id}
                                class="daisy-btn daisy-btn-ghost daisy-btn-xs mt-1 min-h-9 text-primary"
                              >
                                <.icon name="hero-pencil" class="size-3.5" /> {if highlight.note in [
                                                                                    nil,
                                                                                    ""
                                                                                  ],
                                                                                  do: "Add note",
                                                                                  else: "Edit note"}
                              </button>
                              <button
                                id={"learning-highlight-#{highlight.id}-remove"}
                                type="button"
                                phx-click="remove_highlight"
                                phx-value-id={highlight.id}
                                data-confirm="Remove this saved highlight?"
                                class="daisy-btn daisy-btn-ghost daisy-btn-xs mt-1 min-h-9 text-muted-content hover:text-error"
                              >Remove highlight</button>
                            </div>
                          </section>
                        </div>
                      </details>
                    </article>
                  </div>
                </.form>
                <button
                  :if={@more?}
                  id="learning-load-more"
                  type="button"
                  phx-click="load_more"
                  class="daisy-btn daisy-btn-outline daisy-btn-sm mt-3 min-h-10"
                >Load more grids</button>
              </div>
            </section>
          </div>
        </div>
      </div>
    </Layouts.app>
    """
  end
end
