defmodule Dialectic.PublicProfile do
  import Ecto.Query
  alias Dialectic.Accounts.{Graph, User}
  alias Dialectic.{Community, Repo}

  @pin_limit 3
  @page_size 12

  defp visible(query, user) do
    from g in query,
      where: g.user_id == ^user.id and g.is_published and g.is_public,
      where: is_nil(g.is_deleted) or not g.is_deleted,
      where: not is_nil(g.slug) and g.slug != ""
  end

  def set_pin(%User{} = user, slug, pin?) when is_binary(slug) and is_boolean(pin?) do
    Repo.transact(fn ->
      Repo.one!(from u in User, where: u.id == ^user.id, select: u.id, lock: "FOR UPDATE")
      grids = visible(Graph, user)
      pinned = from g in grids, where: not is_nil(g.profile_pinned_at) and g.slug != ^slug
      target = from g in grids, where: g.slug == ^slug

      if pin? and Repo.aggregate(pinned, :count) >= @pin_limit do
        {:error, :limit}
      else
        timestamp = if pin?, do: DateTime.utc_now(:microsecond)

        case Repo.update_all(target, set: [profile_pinned_at: timestamp]) do
          {1, _} -> {:ok, :updated}
          _ -> {:error, :unavailable}
        end
      end
    end)
  end

  def browse(user, params) do
    grids =
      from(g in visible(Community.summaries(), user),
        select_merge: %{pinned_at: g.profile_pinned_at},
        order_by: [desc: g.inserted_at, asc: g.title]
      )
      |> Repo.all()

    topics =
      grids
      |> Enum.flat_map(&tags/1)
      |> Enum.frequencies()
      |> Enum.sort_by(fn {name, count} -> {-count, name} end)
      |> Enum.take(6)

    tag = normalize(params["topic"])
    search = String.slice(params["q"] || "", 0, 120)
    term = normalize(search)

    matches =
      Enum.filter(grids, fn grid ->
        tags = tags(grid)

        (tag == "" or tag in tags) and
          (term == "" or String.contains?(String.downcase(grid.title), term) or
             Enum.any?(tags, &String.contains?(&1, term)))
      end)

    total = length(matches)
    pages = max(1, ceil(total / @page_size))

    page =
      case Integer.parse(to_string(params["page"])) do
        {n, ""} -> n |> max(1) |> min(pages)
        _ -> 1
      end

    pins =
      grids
      |> Enum.filter(& &1.pinned_at)
      |> Enum.sort_by(& &1.pinned_at, {:desc, DateTime})
      |> Enum.take(@pin_limit)

    featured =
      cond do
        term != "" or tag != "" or page > 1 ->
          []

        pins != [] ->
          pins

        length(grids) <= @pin_limit ->
          []

        true ->
          grids
          |> Enum.sort_by(&{&1.has_prompt, &1.thoughts > 0, min(&1.node_count, 30)}, :desc)
          |> Enum.take(@pin_limit)
      end
      |> Enum.map(&%{graph: &1})
      |> Community.enrich(:profile)

    %{
      grids: Enum.slice(matches, (page - 1) * @page_size, @page_size),
      featured: featured,
      pin_count: length(pins),
      pin_limit: @pin_limit,
      topics: topics,
      grid_count: length(grids),
      idea_count: Enum.sum_by(grids, & &1.node_count),
      result_count: total,
      page: page,
      pages: pages,
      search: search,
      topic: tag
    }
  end

  defp tags(grid) do
    (grid.tags || []) |> Enum.map(&normalize/1) |> Enum.reject(&(&1 == "")) |> Enum.uniq()
  end

  defp normalize(value) when is_binary(value), do: value |> String.trim() |> String.downcase()
  defp normalize(_), do: ""
end
