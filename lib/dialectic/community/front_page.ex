defmodule Dialectic.Community.FrontPage do
  use Agent
  import Ecto.Query
  alias Dialectic.{Community, Repo}
  alias Dialectic.Accounts.CuratedGrid

  @ttl_ms 10_000

  def start_link(_opts), do: Agent.start_link(fn -> %{} end, name: __MODULE__)

  def fetch(category, load) when category in ["discover", "all"] do
    {count, version} = catalog_version()
    now = System.monotonic_time(:millisecond)

    case Agent.get(__MODULE__, &Map.get(&1, category)) do
      {^version, expires, result} when expires > now ->
        result

      _ ->
        result = load.(count)
        Agent.update(__MODULE__, &Map.put(&1, category, {version, now + @ttl_ms, result}))
        result
    end
  end

  # Recheck membership and PostgreSQL row versions on every hit, including changes
  # within the same transaction. No graph JSON or per-viewer state is needed.
  defp catalog_version do
    from([g, author] in Community.public_catalog(),
      left_join: pick in CuratedGrid,
      on: pick.graph_title == g.title and pick.section == "curated",
      select:
        {count(),
         fragment(
           "md5(string_agg(concat_ws('/', ?.xmin, ?.ctid, ?.xmin, ?.ctid, ?.xmin), ',' ORDER BY ?))",
           g,
           g,
           author,
           author,
           pick,
           g.title
         )}
    )
    |> Repo.one()
  end
end
