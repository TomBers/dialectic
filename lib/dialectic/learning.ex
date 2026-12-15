defmodule Dialectic.Learning do
  import Ecto.Query

  alias Dialectic.Accounts.{Graph, GraphShare, Note, User}
  alias Dialectic.Follows.Follow
  alias Dialectic.Highlights.Highlight
  alias Dialectic.Learning.{Collection, CollectionGrid, Workspace}
  alias Dialectic.Repo

  def initialize_topics(%User{} = user) do
    initialized =
      from w in Workspace, where: w.user_id == ^user.id and not is_nil(w.topics_initialized_at)

    if Repo.exists?(initialized) do
      {:ok, :already_initialized}
    else
      initialize_new_topics(user)
    end
  end

  defp initialize_new_topics(user) do
    Repo.transact(fn ->
      lock_folders(user)
      Repo.insert!(%Workspace{user_id: user.id}, on_conflict: :nothing)
      workspace = Repo.one!(from w in Workspace, where: w.user_id == ^user.id, lock: "FOR UPDATE")

      if workspace.topics_initialized_at do
        {:ok, :already_initialized}
      else
        topics =
          Repo.all(from g in library_grids(user), select: %{title: g.title, tags: g.tags})
          |> Enum.flat_map(fn grid ->
            (grid.tags || [])
            |> Enum.map(&topic_key/1)
            |> Enum.reject(&(&1 == "" or String.length(&1) > 80))
            |> Enum.uniq()
            |> Enum.map(&{&1, grid.title})
          end)
          |> Enum.group_by(&elem(&1, 0), &elem(&1, 1))
          |> Enum.sort_by(fn {name, titles} -> {-length(titles), name} end)
          |> Enum.take(12)

        existing =
          Repo.all(
            from c in Collection,
              where: c.user_id == ^user.id and is_nil(c.parent_id),
              order_by: c.id
          )

        Enum.each(topics, fn {name, titles} ->
          collection =
            Enum.find(existing, &(topic_key(&1.name) == name)) ||
              Repo.insert!(%Collection{user_id: user.id, name: topic_name(name), origin: :tags})

          now = DateTime.utc_now() |> DateTime.truncate(:second)

          rows =
            user
            |> unfiled_topic_titles(collection, titles)
            |> Enum.map(
              &%{collection_id: collection.id, graph_title: &1, inserted_at: now, updated_at: now}
            )

          Repo.insert_all(CollectionGrid, rows, on_conflict: :nothing)
        end)

        if topics != [] do
          workspace
          |> Ecto.Changeset.change(
            topics_initialized_at: DateTime.utc_now() |> DateTime.truncate(:second)
          )
          |> Repo.update!()
        end

        {:ok, :initialized}
      end
    end)
  end

  defp unfiled_topic_titles(user, %Collection{origin: :manual} = collection, titles) do
    tree_ids = collection_tree_ids(user, collection)

    filed_titles =
      Repo.all(
        from membership in CollectionGrid,
          where: membership.collection_id in ^tree_ids and membership.graph_title in ^titles,
          select: membership.graph_title
      )
      |> MapSet.new()

    Enum.reject(titles, &MapSet.member?(filed_titles, &1))
  end

  defp unfiled_topic_titles(_user, _collection, titles), do: titles

  defp topic_key(tag) when is_binary(tag),
    do: tag |> String.trim() |> String.downcase() |> String.replace(~r/[\s_-]+/u, " ")

  defp topic_key(_tag), do: ""

  defp topic_name(name), do: String.replace(name, ~r/(^|\s)\p{Ll}/u, &String.upcase/1)

  def change_collection(collection \\ %Collection{}, attrs \\ %{}) do
    Collection.changeset(collection, attrs)
  end

  def create_collection(%User{} = user, attrs, parent_id \\ nil) do
    Repo.transact(fn ->
      lock_folders(user)

      with {:ok, parent} <- folder_parent(user, parent_id) do
        %Collection{user_id: user.id, parent_id: parent && parent.id}
        |> change_collection(attrs)
        |> Repo.insert()
      end
    end)
  end

  def get_collection(%User{} = user, id) do
    case Ecto.Type.cast(:id, id) do
      {:ok, id} when is_integer(id) and id > 0 and id <= 9_223_372_036_854_775_807 ->
        Repo.get_by(Collection, id: id, user_id: user.id)

      _ ->
        nil
    end
  end

  def get_collection(_user, _id), do: nil

  def update_collection(user, id, attrs) do
    Repo.transact(fn ->
      lock_folders(user)

      case get_collection(user, id) do
        nil -> {:error, :not_found}
        collection -> collection |> change_collection(attrs) |> Repo.update()
      end
    end)
  end

  def delete_collection(user, id) do
    Repo.transact(fn ->
      lock_folders(user)

      case get_collection(user, id) do
        nil -> {:error, :not_found}
        collection -> Repo.delete(collection)
      end
    end)
  end

  def move_collection(user, id, parent_id) do
    Repo.transact(fn ->
      lock_folders(user)

      with %Collection{origin: :manual} = collection <- get_collection(user, id),
           {:ok, parent} <- folder_parent(user, parent_id) do
        if parent && parent.id in descendant_ids(user, collection.id) do
          {:error, :cycle}
        else
          collection
          |> change_collection()
          |> Ecto.Changeset.put_change(:parent_id, parent && parent.id)
          |> Repo.update()
          |> case do
            {:ok, moved} ->
              moved_ids = descendant_ids(user, moved.id)

              titles =
                from m in CollectionGrid,
                  where: m.collection_id in ^moved_ids,
                  select: m.graph_title

              other_ids = collection_tree_ids(user, moved) -- moved_ids

              Repo.delete_all(
                from m in CollectionGrid,
                  where: m.collection_id in ^other_ids and m.graph_title in subquery(titles)
              )

              {:ok, moved}

            error ->
              error
          end
        end
      else
        _ -> {:error, :invalid_parent}
      end
    end)
  end

  defp folder_parent(_user, id) when id in [nil, "", "root"], do: {:ok, nil}

  defp folder_parent(user, id) do
    case get_collection(user, id) do
      %Collection{origin: :manual} = parent -> {:ok, parent}
      _ -> {:error, :invalid_parent}
    end
  end

  defp lock_folders(user) do
    Repo.one!(from u in User, where: u.id == ^user.id, lock: "FOR UPDATE")
  end

  defp descendant_ids(user, id) do
    rows =
      Repo.all(
        from c in Collection,
          where: c.user_id == ^user.id,
          select: %{id: c.id, parent_id: c.parent_id}
      )

    case Ecto.Type.cast(:id, id) do
      {:ok, id} ->
        if Enum.any?(rows, &(&1.id == id)),
          do: collect_descendants([id], Enum.group_by(rows, & &1.parent_id), MapSet.new()),
          else: []

      _ ->
        []
    end
  end

  defp collect_descendants([], _children, visited), do: MapSet.to_list(visited)

  defp collect_descendants([id | rest], children, visited) do
    if MapSet.member?(visited, id) do
      collect_descendants(rest, children, visited)
    else
      next = Enum.map(Map.get(children, id, []), & &1.id)
      collect_descendants(next ++ rest, children, MapSet.put(visited, id))
    end
  end

  defp with_collection_paths(collections) do
    by_id = Map.new(collections, &{&1.id, &1})

    Enum.map(collections, fn collection ->
      ancestors = collection_ancestors(collection.parent_id, by_id, [])

      Map.merge(collection, %{
        ancestor_ids: Enum.map(ancestors, & &1.id),
        depth: length(ancestors),
        path: Enum.map_join(ancestors ++ [collection], " / ", & &1.name)
      })
    end)
  end

  defp collection_ancestors(nil, _by_id, acc), do: acc

  defp collection_ancestors(id, by_id, acc) do
    case Map.get(by_id, id) do
      nil -> acc
      parent -> collection_ancestors(parent.parent_id, by_id, [parent | acc])
    end
  end

  def list_collections(%User{} = user) do
    accessible_titles = from g in accessible_grids(user), select: g.title

    Repo.all(
      from c in Collection,
        left_join: membership in CollectionGrid,
        on: membership.collection_id == c.id,
        left_join: graph in subquery(accessible_titles),
        on: graph.title == membership.graph_title,
        where: c.user_id == ^user.id,
        group_by: c.id,
        order_by: [asc: fragment("lower(?)", c.name), asc: c.id],
        select: %{
          id: c.id,
          name: c.name,
          description: c.description,
          origin: c.origin,
          parent_id: c.parent_id,
          grid_count: count(graph.title)
        }
    )
    |> with_collection_paths()
  end

  def add_grid(user, collection_id, graph_title) when is_binary(graph_title) do
    Repo.transact(fn ->
      lock_folders(user)

      with %Collection{} = collection <- get_collection(user, collection_id),
           true <- Repo.exists?(from g in accessible_grids(user), where: g.title == ^graph_title),
           {:ok, membership} <-
             %CollectionGrid{collection_id: collection.id, graph_title: graph_title}
             |> Ecto.Changeset.change()
             |> Ecto.Changeset.foreign_key_constraint(:collection_id)
             |> Ecto.Changeset.foreign_key_constraint(:graph_title)
             |> Repo.insert(
               on_conflict: :nothing,
               conflict_target: [:collection_id, :graph_title]
             ) do
        if collection.origin == :manual do
          other_ids = collection_tree_ids(user, collection) -- [collection.id]

          Repo.delete_all(
            from m in CollectionGrid,
              where: m.collection_id in ^other_ids and m.graph_title == ^graph_title
          )
        end

        {:ok, membership}
      else
        {:error, reason} -> {:error, reason}
        _ -> {:error, :not_found}
      end
    end)
  end

  defp collection_tree_ids(user, collection) do
    root = collection_root(user, collection)
    descendant_ids(user, root.id)
  end

  defp collection_root(_user, %Collection{parent_id: nil} = collection), do: collection

  defp collection_root(user, collection),
    do: collection_root(user, get_collection(user, collection.parent_id))

  def remove_grid(user, collection_id, graph_title) when is_binary(graph_title) do
    case get_collection(user, collection_id) do
      nil ->
        {:error, :not_found}

      collection ->
        Repo.delete_all(
          from m in CollectionGrid,
            where: m.collection_id == ^collection.id and m.graph_title == ^graph_title
        )

        :ok
    end
  end

  def list_grids(%User{} = user, opts \\ []) do
    term = search_term(opts)
    query = scope(user, opts)

    query =
      case Keyword.get(opts, :saved_kind) do
        "bookmarks" -> where(query, [bookmarks: b], not is_nil(b.title))
        "highlights" -> where(query, [highlights: h], not is_nil(h.title))
        "unfiled" -> where(query, [filed: f], is_nil(f.title))
        _ -> query
      end

    query =
      case {Keyword.get(opts, :sort), Keyword.get(opts, :saved_kind)} do
        {"title", _} -> order_by(query, [g], asc: fragment("lower(?)", g.title))
        {"opened", _} -> order_by(query, [position: p], desc_nulls_last: p.read_at)
        {_, "bookmarks"} -> order_by(query, [bookmarks: b], desc: b.latest)
        {_, "highlights"} -> order_by(query, [highlights: h], desc: h.latest)
        _ -> query
      end

    limit = opts |> Keyword.get(:limit, 25) |> max(1) |> min(100)
    offset = opts |> Keyword.get(:offset, 0) |> max(0)

    Repo.all(
      from g in query,
        order_by: [desc: g.inserted_at, asc: g.title],
        limit: ^limit,
        offset: ^offset,
        select: map(g, [:title, :slug, :tags, :is_public, :user_id]),
        select_merge: %{last_node_id: as(:position).node_id}
    )
    |> with_saved_items(user)
    |> Dialectic.Learning.Search.add_matches(term)
  end

  def counts(user, opts) do
    Repo.one(
      from [g, bookmarks: b, highlights: h, filed: f] in scope(user, opts),
        select: %{
          "all" => count(g.title),
          "bookmarks" => type(coalesce(sum(b.total), 0), :integer),
          "highlights" => type(coalesce(sum(h.total), 0), :integer),
          "unfiled" => filter(count(g.title), is_nil(f.title))
        }
    )
  end

  defp search_term(opts), do: String.trim(Keyword.get(opts, :search, "")) |> String.slice(0, 200)

  defp scope(user, opts) do
    bookmarks =
      from n in Note,
        where: n.user_id == ^user.id and n.is_noted,
        group_by: n.graph_title,
        select: %{title: n.graph_title, latest: max(n.updated_at), total: count(n.id)}

    highlights =
      from h in Highlight,
        where: h.created_by_user_id == ^user.id,
        group_by: h.mudg_id,
        select: %{title: h.mudg_id, latest: max(h.updated_at), total: count(h.id)}

    filed =
      from m in CollectionGrid,
        join: c in Collection,
        on: c.id == m.collection_id,
        where: c.user_id == ^user.id and c.origin == :manual,
        distinct: true,
        select: %{title: m.graph_title}

    query =
      from g in library_grids(user),
        left_join: b in subquery(bookmarks),
        as: :bookmarks,
        on: b.title == g.title,
        left_join: h in subquery(highlights),
        as: :highlights,
        on: h.title == g.title,
        left_join: f in subquery(filed),
        as: :filed,
        on: f.title == g.title,
        left_join: p in "reading_positions",
        as: :position,
        on: p.graph_title == g.title and p.user_id == ^user.id

    query =
      case Keyword.get(opts, :collection_id) do
        nil ->
          query

        id ->
          ids =
            if Keyword.get(opts, :include_subfolders, false),
              do: descendant_ids(user, id),
              else: [id]

          titles =
            from m in CollectionGrid,
              join: c in Collection,
              on: c.id == m.collection_id,
              where: c.id in ^ids and c.user_id == ^user.id,
              select: m.graph_title

          from g in query, where: g.title in subquery(titles)
      end

    query =
      case Keyword.get(opts, :exclude_collection_id) do
        nil ->
          query

        id ->
          members =
            from m in CollectionGrid,
              join: c in Collection,
              on: c.id == m.collection_id,
              where: c.id == ^id and c.user_id == ^user.id,
              select: m.graph_title

          from g in query, where: g.title not in subquery(members)
      end

    Dialectic.Learning.Search.filter(query, user, search_term(opts))
  end

  def recent(user) do
    reading =
      from g in library_grids(user),
        join: p in "reading_positions",
        on: p.graph_title == g.title and p.user_id == ^user.id,
        order_by: [desc: p.read_at, asc: g.title],
        limit: 1,
        select: {map(g, [:title, :slug, :data]), p.node_id}

    bookmarks =
      from n in Note,
        where: n.user_id == ^user.id and n.is_noted,
        select: %{
          title: n.graph_title,
          node_id: n.node_id,
          at: n.updated_at,
          highlight_id: type(^nil, :integer),
          excerpt: type(^nil, :string)
        }

    highlights =
      from h in Highlight,
        where: h.created_by_user_id == ^user.id,
        select: %{
          title: h.mudg_id,
          node_id: h.node_id,
          at: h.updated_at,
          highlight_id: h.id,
          excerpt: h.selected_text_snapshot
        }

    saved =
      from g in accessible_grids(user),
        join: item in subquery(union_all(bookmarks, ^highlights)),
        on: item.title == g.title,
        order_by: [desc: item.at, asc: g.title, asc: item.node_id],
        limit: 1,
        select: {map(g, [:title, :slug, :data]), item.node_id, item.highlight_id, item.excerpt}

    %{reading: recent_link(Repo.one(reading)), saved: recent_link(Repo.one(saved))}
  end

  defp recent_link(nil), do: nil
  defp recent_link({grid, id}), do: recent_link({grid, id, nil, nil})

  defp recent_link({grid, id, highlight, excerpt}) do
    node = Enum.find((grid.data || %{})["nodes"] || [], &(&1["id"] == id))

    if node && node["deleted"] not in [true, "true"] && node["compound"] not in [true, "true"] do
      %{
        title: grid.title,
        slug: grid.slug,
        node_id: id,
        highlight: highlight,
        text:
          excerpt || DialecticWeb.Utils.NodeTitleHelper.extract_node_title(node, max_length: 100)
      }
    end
  end

  def file_grids(user, collection_id, [title]) when is_binary(title) do
    add_grid(user, collection_id, title)
  end

  def file_grids(user, collection_id, [_ | _] = titles) do
    Repo.transact(fn ->
      lock_folders(user)

      available =
        from [g, filed: f] in scope(user, []),
          where: is_nil(f.title) and g.title in ^titles

      with %{origin: :manual} = collection <- get_collection(user, collection_id),
           true <- Repo.aggregate(available, :count) == length(titles) do
        now = DateTime.utc_now(:second)

        rows =
          Enum.map(
            titles,
            &%{graph_title: &1, collection_id: collection.id, inserted_at: now, updated_at: now}
          )

        Repo.insert_all(CollectionGrid, rows)
        {:ok, collection}
      else
        _ -> {:error, :not_found}
      end
    end)
  end

  def file_grids(_, _, _), do: {:error, :not_found}

  def create_and_file(user, attrs, titles) do
    Repo.transact(fn ->
      with {:ok, collection} <- create_collection(user, attrs),
           {:ok, _} <- file_grids(user, collection.id, titles) do
        {:ok, collection}
      end
    end)
  end

  def get_highlight(user, id) do
    id = saved_item_id(id)
    accessible = from g in accessible_grids(user), select: g.title

    Repo.one(
      from h in Highlight,
        where:
          h.id == ^id and h.created_by_user_id == ^user.id and h.mudg_id in subquery(accessible)
    )
  end

  def remove_bookmark(%User{} = user, id) do
    case Repo.get_by(Note, id: saved_item_id(id), user_id: user.id, is_noted: true) do
      nil -> {:error, :not_found}
      note -> Dialectic.DbActions.Notes.remove_note(note.graph_title, note.node_id, user)
    end
  end

  def remove_highlight(%User{} = user, id) do
    case Repo.get_by(Highlight, id: saved_item_id(id), created_by_user_id: user.id) do
      nil -> {:error, :not_found}
      highlight -> Dialectic.Highlights.delete_highlight(highlight)
    end
  end

  defp saved_item_id(id) do
    case Ecto.Type.cast(:id, id) do
      {:ok, id} when is_integer(id) and id > 0 and id <= 9_223_372_036_854_775_807 -> id
      _ -> -1
    end
  end

  defp with_saved_items([], _user), do: []

  defp with_saved_items(grids, user) do
    titles = Enum.map(grids, & &1.title)

    paths =
      Repo.all(
        from c in Collection,
          where: c.user_id == ^user.id,
          select: map(c, [:id, :name, :parent_id])
      )
      |> with_collection_paths()
      |> Map.new(&{&1.id, &1.path})

    bookmarks =
      Repo.all(
        from n in Note,
          where: n.user_id == ^user.id and n.is_noted == true and n.graph_title in ^titles,
          order_by: [desc: n.updated_at],
          preload: [:graph]
      )
      |> Enum.map(fn note ->
        %{
          id: note.id,
          graph_title: note.graph_title,
          node_id: note.node_id,
          title: saved_node_title(note.graph, note.node_id)
        }
      end)
      |> Enum.group_by(& &1.graph_title)

    highlights =
      Repo.all(
        from h in Highlight,
          where: h.created_by_user_id == ^user.id and h.mudg_id in ^titles,
          order_by: [desc: h.updated_at]
      )
      |> Enum.group_by(& &1.mudg_id)

    memberships =
      Repo.all(
        from m in CollectionGrid,
          join: c in Collection,
          on: c.id == m.collection_id,
          where: c.user_id == ^user.id and m.graph_title in ^titles,
          order_by: c.name,
          select: %{graph_title: m.graph_title, id: c.id, name: c.name, origin: c.origin}
      )
      |> Enum.map(&Map.put(&1, :path, Map.get(paths, &1.id, &1.name)))
      |> Enum.group_by(& &1.graph_title)

    Enum.map(grids, fn grid ->
      Map.merge(grid, %{
        bookmarks: Map.get(bookmarks, grid.title, []),
        highlights: Map.get(highlights, grid.title, []),
        collections: Map.get(memberships, grid.title, [])
      })
    end)
  end

  defp saved_node_title(graph, node_id) do
    nodes = Map.get(graph.data || %{}, "nodes", [])
    node = Enum.find(nodes, &(Map.get(&1, "id") == node_id))

    if node,
      do: DialecticWeb.Utils.NodeTitleHelper.extract_node_title(node, max_length: 100),
      else: "Saved answer"
  end

  defp library_grids(user) do
    noted =
      from n in Note, where: n.user_id == ^user.id and n.is_noted == true, select: n.graph_title

    highlighted = from h in Highlight, where: h.created_by_user_id == ^user.id, select: h.mudg_id

    followed =
      from f in Follow,
        where: f.follower_user_id == ^user.id and f.target_type == "graph",
        select: f.graph_title

    shared = shared_titles(user)

    collected =
      from m in CollectionGrid,
        join: c in Collection,
        on: c.id == m.collection_id,
        where: c.user_id == ^user.id,
        select: m.graph_title

    from g in accessible_grids(user),
      where:
        g.user_id == ^user.id or g.title in subquery(noted) or
          g.title in subquery(highlighted) or g.title in subquery(followed) or
          g.title in subquery(shared) or g.title in subquery(collected)
  end

  defp accessible_grids(%User{} = user) do
    shared = shared_titles(user)

    from g in Graph,
      where: g.is_deleted == false or is_nil(g.is_deleted),
      where: g.user_id == ^user.id or g.is_public == true or g.title in subquery(shared)
  end

  defp shared_titles(user) do
    from s in GraphShare, where: s.email == ^user.email, select: s.graph_title
  end
end
