defmodule Dialectic.ReadingPositions do
  import Ecto.Query
  alias Dialectic.Repo

  def previous(nil, _title), do: nil

  def previous(%{id: user_id}, title) do
    position =
      Repo.one(
        from p in "reading_positions",
          where: p.user_id == ^user_id and p.graph_title == ^title,
          select: {p.node_id, type(p.read_at, :utc_datetime)}
      )

    case position do
      nil ->
        nil

      {id, timestamp} ->
        updates =
          Repo.one(
            from log in Dialectic.GridActivity.Log,
              where:
                log.graph_title == ^title and log.inserted_at > ^timestamp and
                  not is_nil(log.node_id),
              select: count(log.node_id, :distinct)
          )

        %{id: id, updates: updates}
    end
  end

  def remember(nil, _, _), do: :ok
  def remember(_, _, id) when id in [nil, "1", "start"], do: :ok

  def remember(%{id: user_id}, title, id) do
    Repo.insert_all(
      "reading_positions",
      [
        %{
          user_id: user_id,
          graph_title: title,
          node_id: id,
          read_at: NaiveDateTime.utc_now(:second)
        }
      ],
      conflict_target: [:user_id, :graph_title],
      on_conflict: {:replace, [:node_id, :read_at]}
    )

    :ok
  end
end
