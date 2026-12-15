defmodule Dialectic.DbActions.Graphs do
  alias Dialectic.Repo
  alias Dialectic.Accounts.Graph
  alias Dialectic.GridActivity

  import Ecto.Query

  @min_node_count 4

  @doc """
  Generates a URL-friendly slug from a title.
  Creates a slug like "my-graph-title-a1b2c3" with a short random suffix for uniqueness.
  """
  def generate_slug(title) do
    base_slug =
      title
      |> String.downcase()
      |> String.slice(0, 50)
      |> String.replace(~r/[^a-z0-9\s-]/, "")
      |> String.replace(~r/\s+/, "-")
      |> String.replace(~r/-+/, "-")
      |> String.trim("-")

    base_slug = if base_slug == "", do: "graph", else: base_slug

    # Add a short random suffix for uniqueness
    suffix = :crypto.strong_rand_bytes(3) |> Base.encode16(case: :lower)
    "#{base_slug}-#{suffix}"
  end

  @doc """
  Generates a unique slug, checking for collisions and retrying if necessary.
  """
  def generate_unique_slug(title, max_attempts \\ 5) do
    Enum.find_value(1..max_attempts, fn _ ->
      slug = generate_slug(title)
      if Repo.get_by(Graph, slug: slug), do: nil, else: slug
    end) ||
      generate_slug(title <> "-#{:crypto.strong_rand_bytes(8) |> Base.encode16(case: :lower)}")
  end

  @doc """
  Sanitizes a graph title to ensure it is valid for URLs and storage.
  """
  def sanitize_title(title) do
    sanitized =
      title
      |> String.replace(~r/[\s\x00-\x1F\x7F]+/u, " ")
      |> String.slice(0, 140)
      |> String.trim()
      |> String.replace("/", "-")

    if sanitized == "", do: "untitled-idea", else: sanitized
  end

  def create_unique_graph(title, user, prompt_mode, opts \\ []) do
    create_unique_graph(title, title, user, prompt_mode, opts, 5)
  end

  defp create_unique_graph(_title, _candidate, _user, _prompt_mode, _opts, 0),
    do: {:error, :title_conflict}

  defp create_unique_graph(title, candidate, user, prompt_mode, opts, attempts) do
    case create_new_graph(candidate, user, prompt_mode, opts) do
      {:error, %Ecto.Changeset{} = changeset} = error ->
        if Enum.any?(changeset.errors, fn
             {:title, {_message, metadata}} -> metadata[:constraint] == :unique
             _ -> false
           end) do
          suffix = :crypto.strong_rand_bytes(4) |> Base.encode16(case: :lower)

          create_unique_graph(
            title,
            "#{title} (#{suffix})",
            user,
            prompt_mode,
            opts,
            attempts - 1
          )
        else
          error
        end

      result ->
        result
    end
  end

  @doc """
  Creates a new graph with the given title.
  """
  def create_new_graph(title, user \\ nil, prompt_mode \\ "university", opts \\ []) do
    data = %{
      "nodes" => [
        %{
          "id" => "1",
          "content" => "## " <> title,
          "class" => "origin",
          "user" => "",
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        }
      ],
      "edges" => []
    }

    token = generate_share_token()
    slug = generate_unique_slug(title)

    changeset =
      %Graph{user_id: user && user.id}
      |> Graph.changeset(%{
        title: title,
        data: Keyword.get(opts, :initial_data, data),
        is_public: Keyword.get(opts, :is_public, true),
        is_locked: false,
        is_deleted: false,
        is_published: true,
        share_token: token,
        slug: slug,
        prompt_mode: prompt_mode
      })
      |> Ecto.Changeset.validate_required([:is_public])
      |> require_private_owner()

    result = Repo.transact(fn -> Repo.insert(changeset, mode: :savepoint) end)

    case result do
      {:ok, graph} ->
        _ = GridActivity.record_graph_created_async(graph.title, user)
        maybe_tag_graph(graph)
        {:ok, graph}

      error ->
        error
    end
  end

  def private_copy(title, %Dialectic.Accounts.User{} = user) do
    with %Graph{is_public: true, is_deleted: deleted, data: %{"nodes" => nodes, "edges" => edges}} =
           source <- get_graph_by_title(title),
         true <- deleted in [false, nil] and is_list(nodes) and is_list(edges) do
      visible =
        for node <- nodes,
            node["deleted"] not in [true, "true"],
            node["compound"] not in [true, "true"] do
          node
          |> Map.take(
            ~w(id content class source_text prompt_kind response_level grounding_metadata)
          )
          |> Map.merge(%{
            "noted_by" => [],
            "user" => "",
            "deleted" => false,
            "compound" => false,
            "parent" => nil
          })
        end

      ids = MapSet.new(visible, & &1["id"])

      connections =
        for %{"data" => %{"source" => from, "target" => to}} <- edges,
            MapSet.member?(ids, from),
            MapSet.member?(ids, to),
            do: %{"data" => %{"id" => "#{from}_#{to}", "source" => from, "target" => to}}

      data = %{"nodes" => visible, "edges" => connections}

      if MapSet.member?(ids, "1") do
        create_unique_graph(sanitize_title("Copy of " <> title), user, source.prompt_mode,
          is_public: false,
          initial_data: data
        )
      else
        {:error, :unavailable}
      end
    else
      _ -> {:error, :unavailable}
    end
  end

  def private_copy(_, _), do: {:error, :unavailable}

  defp require_private_owner(changeset) do
    if Ecto.Changeset.get_field(changeset, :is_public) == false do
      Ecto.Changeset.validate_required(changeset, [:user_id])
    else
      changeset
    end
  end

  defp maybe_tag_graph(graph) do
    auto_tagger =
      Application.get_env(
        :dialectic,
        :auto_tagger_module,
        Dialectic.Categorisation.AutoTagger
      )

    auto_tagger.tag_graph(graph)
  end

  def list_graphs do
    # query =
    #   from p in Graph,
    #     select: p.title

    Repo.all(Graph)
  end

  def all_graphs_with_notes(search_term \\ "", opts \\ []) do
    search_term = String.trim(search_term)
    search_pattern = "%#{search_term}%"
    limit = Keyword.get(opts, :limit)

    query =
      from g in Dialectic.Accounts.Graph,
        where: g.is_published == true,
        where: g.is_public == true,
        where: g.is_deleted == false or is_nil(g.is_deleted),
        where: ilike(g.title, ^search_pattern)

    query =
      if search_term == "" do
        from g in query,
          where:
            fragment(
              "COALESCE(CASE WHEN jsonb_typeof(?->'nodes') = 'array' THEN jsonb_array_length(?->'nodes') ELSE 0 END, 0) >= ?",
              g.data,
              g.data,
              ^@min_node_count
            )
      else
        query
      end

    query =
      from g in query,
        left_join: n in assoc(g, :notes),
        left_join: author in Dialectic.Accounts.User,
        on: author.id == g.user_id,
        group_by: [g.title, author.username],
        order_by: [desc: g.inserted_at],
        select: {g, count(n.id), author.username}

    query =
      if limit do
        from q in query, limit: ^limit
      else
        query
      end

    Dialectic.Repo.all(query)
  end

  def list_seedlings(limit \\ 10) do
    query =
      from g in Graph,
        where: g.is_published == true,
        where: g.is_public == true,
        where: g.is_deleted == false or is_nil(g.is_deleted),
        where: fragment("jsonb_array_length(?->'nodes') < ?", g.data, 5),
        left_join: author in Dialectic.Accounts.User,
        on: author.id == g.user_id,
        order_by: [desc: g.inserted_at],
        limit: ^limit,
        select: {g, author.username}

    Repo.all(query)
  end

  def list_deep_dives(limit \\ 10) do
    query =
      from g in Graph,
        where: g.is_published == true,
        where: g.is_public == true,
        where: g.is_deleted == false or is_nil(g.is_deleted),
        where: fragment("jsonb_array_length(?->'nodes') > ?", g.data, 20),
        left_join: author in Dialectic.Accounts.User,
        on: author.id == g.user_id,
        order_by: [desc: g.updated_at],
        select: {g, author.username}

    query = if is_integer(limit), do: from(q in query, limit: ^limit), else: query

    Repo.all(query)
  end

  def list_popular_tags(limit \\ 10) do
    query = public_tag_rows_query() |> tag_counts_query()
    query = if is_integer(limit), do: from(t in query, limit: ^limit), else: query
    Repo.all(query)
  end

  def search_public_tags(term, opts \\ []) do
    term = if is_binary(term), do: normalize_tag(term), else: ""
    limit = opts |> Keyword.get(:limit, 50) |> max(1) |> min(50)
    offset = opts |> Keyword.get(:offset, 0) |> max(0)
    query = public_tag_rows_query()

    query =
      if term == "" do
        query
      else
        pattern = "%" <> String.replace(term, ~r/[\\%_]/, fn char -> "\\" <> char end) <> "%"
        from t in query, where: like(fragment("lower(btrim(?))", t.tag), ^pattern)
      end

    topics =
      query
      |> tag_counts_query()
      |> limit(^(limit + 1))
      |> offset(^offset)
      |> Repo.all()

    %{topics: Enum.take(topics, limit), has_more?: length(topics) > limit}
  end

  def count_public_tags do
    public_tag_rows_query()
    |> select([t], fragment("count(DISTINCT lower(btrim(?)))", t.tag))
    |> Repo.one()
  end

  def public_tag_label(tag) when is_binary(tag) do
    normalized = normalize_tag(tag)

    public_tag_rows_query()
    |> where([t], fragment("lower(btrim(?))", t.tag) == ^normalized)
    |> select([t], fragment("min(btrim(?))", t.tag))
    |> Repo.one()
  end

  defp public_tag_rows_query do
    tags_query =
      from g in Graph,
        join: author in Dialectic.Accounts.User,
        on: author.id == g.user_id,
        where: g.is_published == true,
        where: g.is_public == true,
        where: g.is_deleted == false or is_nil(g.is_deleted),
        select: %{tag: fragment("unnest(?)", g.tags), graph_title: g.title}

    from t in subquery(tags_query), where: fragment("btrim(?) != ''", t.tag)
  end

  defp tag_counts_query(query) do
    from t in query,
      group_by: fragment("lower(btrim(?))", t.tag),
      order_by: [
        desc: count(t.graph_title, :distinct),
        asc: fragment("lower(btrim(?))", t.tag)
      ],
      select: {fragment("min(btrim(?))", t.tag), count(t.graph_title, :distinct)}
  end

  def browse_public_graphs(opts \\ []) do
    category = Keyword.get(opts, :category)
    summaries = Dialectic.Community.summaries() |> Dialectic.Community.with_activity()
    query = from g in subquery(summaries), select: g

    query =
      case category do
        mode when mode in ["discover", "all"] -> from g in query, where: not is_nil(g.author_id)
        "active" -> from g in query, where: not is_nil(g.author_id) and not is_nil(g.activity_at)
        _ -> query
      end

    search = opts |> Keyword.get(:search, "") |> String.trim()
    tag = Keyword.get(opts, :tag)

    query =
      if search == "" do
        query
      else
        matching_titles = Dialectic.Search.matching_graph_titles(search)
        from g in query, where: g.title in subquery(matching_titles)
      end

    query =
      if is_binary(tag) and tag != "" do
        from g in query,
          where:
            fragment(
              "EXISTS (SELECT 1 FROM unnest(?) AS tag WHERE lower(btrim(tag)) = ?)",
              g.tags,
              ^normalize_tag(tag)
            )
      else
        query
      end

    query =
      case Keyword.get(opts, :category) do
        "curated" ->
          from g in query, where: g.curated

        "partners" ->
          featured =
            from c in Dialectic.Accounts.CuratedGrid,
              where: c.section == "featured",
              select: c.graph_title

          from g in query, where: g.title in subquery(featured)

        _ ->
          query
      end

    query =
      case Keyword.get(opts, :size) do
        "large" -> from g in query, where: g.node_count > 20
        "medium" -> from g in query, where: g.node_count >= 5 and g.node_count <= 20
        "small" -> from g in query, where: g.node_count < 5
        _ -> query
      end

    page_size = Keyword.get(opts, :page_size, 12) |> max(1) |> min(50)

    catalog? =
      category in ["discover", "all"] and search == "" and tag in [nil, ""] and
        Keyword.get(opts, :size) in [nil, "all"]

    load = fn count -> browse_page(query, opts, category, search, page_size, count) end

    cond do
      catalog? and page_size == 12 and Keyword.get(opts, :page, 1) == 1 and
          Keyword.get(opts, :sort, "newest") == "newest" ->
        Dialectic.Community.FrontPage.fetch(category, load)

      catalog? ->
        load.(Repo.aggregate(Dialectic.Community.public_catalog(), :count))

      true ->
        load.(Repo.aggregate(query, :count))
    end
  end

  defp browse_page(query, opts, category, search, page_size, total_count) do
    page_count = max(1, div(total_count + page_size - 1, page_size))
    page = Keyword.get(opts, :page, 1) |> max(1) |> min(page_count)

    query =
      case Keyword.get(opts, :sort, "newest") do
        _ when category == "active" ->
          from g in query, order_by: [desc: g.activity_at, asc: g.title]

        _ when category == "discover" ->
          Dialectic.Community.discover(query)

        "updated" ->
          from g in query, order_by: [desc: g.updated_at, asc: g.title]

        "largest" ->
          from g in query, order_by: [desc: g.node_count, desc: g.inserted_at, asc: g.title]

        _ ->
          from g in query, order_by: [desc: g.inserted_at, asc: g.title]
      end

    entries =
      query
      |> limit(^page_size)
      |> offset(^((page - 1) * page_size))
      |> Repo.all()
      |> Enum.map(fn row ->
        %{
          id: row.title,
          graph: Map.drop(row, [:author_name, :author_avatar_url]),
          author_name: row.author_name,
          author_avatar_url: row.author_avatar_url
        }
      end)
      |> Dialectic.Community.enrich(category)

    entries =
      if search == "" do
        entries
      else
        matches = Dialectic.Search.public_matches(search, Enum.map(entries, & &1.graph.title))
        Enum.map(entries, &Map.put(&1, :matches, Map.get(matches, &1.graph.title, [])))
      end

    %{
      entries: entries,
      total_count: total_count,
      page: page,
      page_count: page_count,
      page_size: page_size
    }
  end

  def list_public_creators(tag, opts \\ [])

  def list_public_creators(tag, opts) when is_binary(tag) and tag != "" do
    normalized_tag = normalize_tag(tag)

    query =
      from g in Graph,
        join: user in Dialectic.Accounts.User,
        on: user.id == g.user_id,
        where: g.is_public == true and g.is_published == true,
        where: g.is_deleted == false or is_nil(g.is_deleted),
        where: not is_nil(user.username) and user.username != "",
        where:
          fragment(
            "EXISTS (SELECT 1 FROM unnest(?) AS tag WHERE lower(btrim(tag)) = ?)",
            g.tags,
            ^normalized_tag
          ),
        group_by: [user.id, user.username, user.avatar_path],
        order_by: [desc: count(g.title), desc: max(g.updated_at), asc: user.id],
        limit: 6,
        select: %{
          id: user.id,
          username: user.username,
          avatar_url: user.avatar_path,
          grid_count: count(g.title)
        }

    query =
      case Keyword.get(opts, :exclude_user_id) do
        nil -> query
        user_id -> from [_g, user] in query, where: user.id != ^user_id
      end

    Repo.all(query)
  end

  def list_public_creators(_tag, _opts), do: []

  @doc """
  Returns every topic used by a public, published grid with its frequency.

  Topics are sourced from persisted graph tags, which are generated by the
  categorisation pipeline when grids are created or updated.
  """
  def list_all_tags do
    list_popular_tags(nil)
  end

  def normalize_tag(tag) when is_binary(tag), do: tag |> String.trim() |> String.downcase()

  def list_graphs_by_tag(tag, limit \\ 20) do
    query =
      from g in Graph,
        where: g.is_published == true,
        where: g.is_public == true,
        where: g.is_deleted == false or is_nil(g.is_deleted),
        where:
          fragment(
            "EXISTS (SELECT 1 FROM unnest(?) AS graph_tag(value) WHERE lower(btrim(value)) = ?)",
            g.tags,
            ^normalize_tag(tag)
          ),
        left_join: author in Dialectic.Accounts.User,
        on: author.id == g.user_id,
        order_by: [desc: g.updated_at],
        select: {g, author.username}

    query = if is_integer(limit), do: from(q in query, limit: ^limit), else: query

    Repo.all(query)
  end

  @doc """
  Lists graphs that have been soft-deleted (hidden from homepage).
  Used by admin interface.
  """
  def list_deleted_graphs(limit \\ 50) do
    query =
      from g in Graph,
        where: g.is_deleted == true,
        left_join: author in Dialectic.Accounts.User,
        on: author.id == g.user_id,
        order_by: [desc: g.updated_at],
        limit: ^limit,
        select: {g, author.username}

    Repo.all(query)
  end

  @doc """
  Soft deletes a graph by setting is_deleted to true.
  Homepage visibility depends on homepage queries excluding soft-deleted graphs.
  """
  def soft_delete_graph(title) do
    case get_graph_by_title(title) do
      nil ->
        {:error, :not_found}

      graph ->
        graph
        |> Graph.changeset(%{is_deleted: true})
        |> Repo.update()
    end
  end

  @doc """
  Soft deletes a graph only if the user owns it.
  Returns {:ok, graph} on success, {:error, :not_found} if graph doesn't exist,
  or {:error, :unauthorized} if the user doesn't own the graph.
  """
  def soft_delete_user_graph(title, user) do
    case get_graph_by_title(title) do
      nil ->
        {:error, :not_found}

      %Graph{user_id: user_id} = graph when user_id == user.id ->
        graph
        |> Graph.changeset(%{is_deleted: true})
        |> Repo.update()

      _graph ->
        {:error, :unauthorized}
    end
  end

  @doc """
  Restores a soft-deleted graph by setting is_deleted to false.
  """
  def restore_graph(title) do
    case get_graph_by_title(title) do
      nil ->
        {:error, :not_found}

      graph ->
        graph
        |> Graph.changeset(%{is_deleted: false})
        |> Repo.update()
    end
  end

  @doc """
  Retrieves a graph by its title.
  """
  def get_graph_by_title(title) do
    Repo.get_by(Graph, title: title)
  end

  @doc """
  Retrieves a graph by its slug.
  """
  def get_graph_by_slug(slug) do
    Repo.get_by(Graph, slug: slug)
  end

  @doc """
  Retrieves a graph by either slug or title (for backward compatibility).
  Tries slug first, then falls back to title.
  """
  def get_graph_by_slug_or_title(identifier) do
    get_graph_by_slug(identifier) || get_graph_by_title(identifier)
  end

  @doc """
  Saves (updates) the graph data for the graph with the given title.
  Returns {:ok, graph} if successful or {:error, changeset} if not.
  If no graph is found, returns {:error, :not_found}.
  """
  def save_graph(title, data) do
    case get_graph_by_title(title) do
      nil ->
        {:error, :not_found}

      graph ->
        graph
        |> Graph.changeset(%{data: data})
        |> Repo.update()
    end
  end

  def update_tags(graph, tags) when is_list(tags) do
    case graph |> Graph.changeset(%{tags: tags}) |> Repo.update() do
      {:ok, updated_graph} ->
        GraphManager.update_graph_struct(updated_graph.title, updated_graph)

        Phoenix.PubSub.broadcast(
          Dialectic.PubSub,
          "graph_update:#{updated_graph.title}",
          {:graph_tags_updated, updated_graph.title, tags}
        )

        Phoenix.PubSub.broadcast(
          Dialectic.PubSub,
          "graphs",
          {:tags_updated, updated_graph.title, tags}
        )

        {:ok, updated_graph}

      error ->
        error
    end
  end

  def toggle_graph_locked(graph, user) do
    update_access_setting(graph, user, :is_locked)
  end

  def toggle_graph_public(graph, user) do
    Dialectic.Integrations.GridVisibility.change(graph, user, :toggle)
  end

  def set_graph_public(graph, user, public?) when is_boolean(public?) do
    Dialectic.Integrations.GridVisibility.change(graph, user, public?)
  end

  defp update_access_setting(graph, user, field, value \\ :toggle) do
    graph = Repo.get(Graph, graph.title)

    if Dialectic.DbActions.Sharing.can_manage?(user, graph) do
      value = if value == :toggle, do: !Map.fetch!(graph, field), else: value

      with {:ok, graph} <- Dialectic.DbActions.Sharing.ensure_share_token(graph),
           {:ok, updated_graph} <-
             graph |> Graph.changeset(%{field => value}) |> Repo.update() do
        Phoenix.PubSub.broadcast(
          Dialectic.PubSub,
          "graph_update:#{graph.title}",
          {:graph_access_updated, graph.title}
        )

        {:ok, updated_graph}
      end
    else
      {:error, :forbidden}
    end
  end

  @doc """
  Saves graph data only when the snapshot revision is newer than the stored revision.

  Timestamp strings from jobs created before data revisions were introduced are
  converted to microsecond revisions for backwards compatibility.
  """
  def save_graph_if_newer(title, data, revision) when is_integer(revision) do
    updated_at = DateTime.utc_now() |> DateTime.truncate(:second)

    {count, _} =
      from(g in Graph,
        where: g.title == ^title and g.data_revision < ^revision
      )
      |> Repo.update_all(set: [data: data, data_revision: revision, updated_at: updated_at])

    if count == 1 do
      {:ok, :updated}
    else
      {:error, :stale}
    end
  end

  def save_graph_if_newer(title, data, iso_ts) when is_binary(iso_ts) do
    with {:ok, ts, _offset} <- DateTime.from_iso8601(iso_ts) do
      save_graph_if_newer(title, data, DateTime.to_unix(ts, :microsecond))
    else
      _ -> {:error, :invalid_timestamp}
    end
  end

  defp generate_share_token do
    :crypto.strong_rand_bytes(16) |> Base.url_encode64(padding: false)
  end

  @doc """
  Lists curated grids for a given section, with the graph author info.
  Sections: "curated", "featured"
  Excludes soft-deleted graphs.
  """
  def list_curated_grids(section, limit \\ 12) do
    alias Dialectic.Accounts.CuratedGrid

    from(cg in CuratedGrid,
      where: cg.section == ^section,
      join: g in Graph,
      on: g.title == cg.graph_title,
      left_join: author in Dialectic.Accounts.User,
      on: author.id == g.user_id,
      where: g.is_published == true,
      where: g.is_public == true,
      where: g.is_deleted == false or is_nil(g.is_deleted),
      order_by: [asc: cg.position, desc: cg.inserted_at],
      limit: ^limit,
      select: %{
        graph: g,
        author_name: author.username,
        note: cg.note,
        section: cg.section
      }
    )
    |> Repo.all()
  end

  @doc """
  Adds a graph to a curated section.
  """
  def add_curated_grid(attrs) do
    alias Dialectic.Accounts.CuratedGrid

    %CuratedGrid{}
    |> CuratedGrid.changeset(attrs)
    |> Repo.insert(
      on_conflict: {:replace, [:curator_id, :note, :position, :updated_at]},
      conflict_target: [:graph_title, :section]
    )
  end

  @doc """
  Removes a graph from a curated section.
  """
  def remove_curated_grid(graph_title, section) do
    alias Dialectic.Accounts.CuratedGrid

    from(cg in CuratedGrid,
      where: cg.graph_title == ^graph_title,
      where: cg.section == ^section
    )
    |> Repo.delete_all()
  end
end
