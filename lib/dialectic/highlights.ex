defmodule Dialectic.Highlights do
  @moduledoc """
  The Highlights context.
  """

  import Ecto.Query, warn: false
  alias Dialectic.Repo

  alias Dialectic.Highlights.Highlight

  @topic_prefix "highlights"

  def with_linked_quote(personal, nil), do: personal

  def with_linked_quote(personal, quote) do
    Enum.uniq_by(personal ++ [%{quote | links: [], note: nil}], & &1.id)
  end

  def for_reader(_graph, nil), do: []

  def for_reader(graph, %{id: id}),
    do: list_highlights_with_links(mudg_id: graph, created_by_user_id: id)

  def subscribe(_mudg_id, nil), do: :ok

  def subscribe(mudg_id, %{id: user_id}) do
    Phoenix.PubSub.subscribe(Dialectic.PubSub, "#{@topic_prefix}:#{user_id}:#{mudg_id}")
  end

  defp broadcast({:ok, highlight}, event) do
    Phoenix.PubSub.broadcast(
      Dialectic.PubSub,
      "#{@topic_prefix}:#{highlight.created_by_user_id}:#{highlight.mudg_id}",
      {event, highlight}
    )

    {:ok, highlight}
  end

  defp broadcast({:error, _reason} = error, _event), do: error

  @doc """
  Returns the list of highlights.

  ## Examples

      iex> list_highlights()
      [%Highlight{}, ...]

  """
  def list_highlights do
    Repo.all(Highlight)
  end

  @doc """
  Returns the list of highlights matching the given criteria.

  ## Options

    * `:mudg_id` - The ID (title) of the graph.
    * `:node_id` - The ID of the node.
    * `:created_by_user_id` - The ID of the user who created the highlight.

  ## Examples

      iex> list_highlights(mudg_id: "graph-title")
      [%Highlight{}, ...]

  """
  def list_highlights(criteria) do
    query = from(h in Highlight)

    query =
      Enum.reduce(criteria, query, fn
        {:mudg_id, mudg_id}, query ->
          from q in query, where: q.mudg_id == ^mudg_id

        {:created_by_user_id, user_id}, query ->
          from q in query, where: q.created_by_user_id == ^user_id

        {:node_id, node_id}, query ->
          from q in query, where: q.node_id == ^node_id

        _, query ->
          query
      end)

    query = from q in query, order_by: [desc: q.inserted_at]

    Repo.all(query)
  end

  def list_user_highlights(%Dialectic.Accounts.User{id: user_id}),
    do: list_user_highlights(user_id)

  def list_user_highlights(nil), do: []

  def list_user_highlights(user_id) when is_integer(user_id) do
    Highlight
    |> where([h], h.created_by_user_id == ^user_id)
    |> order_by([h], desc: h.inserted_at)
    |> preload([:mudg])
    |> Repo.all()
  end

  @doc """
  Gets a single highlight.

  Raises `Ecto.NoResultsError` if the Highlight does not exist.

  ## Examples

      iex> get_highlight!(123)
      %Highlight{}

      iex> get_highlight!(456)
      ** (Ecto.NoResultsError)

  """
  def get_highlight!(id), do: Repo.get!(Highlight, id)

  @doc """
  Gets a single highlight.

  Returns `nil` if the Highlight does not exist.

  ## Examples

      iex> get_highlight(123)
      %Highlight{}

      iex> get_highlight(456)
      nil

  """
  def get_highlight(id), do: Repo.get(Highlight, id)

  @doc """
  Creates a highlight.

  ## Examples

      iex> create_highlight(%{field: value})
      {:ok, %Highlight{}}

      iex> create_highlight(%{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def create_highlight(attrs \\ %{}) do
    %Highlight{}
    |> Highlight.changeset(attrs)
    |> Repo.insert()
    |> broadcast(:created)
  end

  @doc """
  Updates a highlight.

  ## Examples

      iex> update_highlight(highlight, %{field: new_value})
      {:ok, %Highlight{}}

      iex> update_highlight(highlight, %{field: bad_value})
      {:error, %Ecto.Changeset{}}

  """
  def update_highlight(%Highlight{} = highlight, attrs) do
    highlight
    |> Highlight.changeset(attrs)
    |> Repo.update()
    |> broadcast(:updated)
  end

  @doc """
  Adds a link between a highlight and a node.

  ## Examples

      iex> add_link(1, "node_123", "explain")
      {:ok, %HighlightLink{}}

      iex> add_link(1, "node_123", "pro")
      {:ok, %HighlightLink{}}

  """
  def add_link(highlight_id, node_id, link_type) when is_integer(highlight_id) do
    alias Dialectic.Highlights.HighlightLink

    %HighlightLink{}
    |> HighlightLink.changeset(%{
      highlight_id: highlight_id,
      node_id: node_id,
      link_type: link_type
    })
    |> Repo.insert()
    |> tap(fn
      {:ok, _link} -> broadcast({:ok, get_highlight!(highlight_id)}, :updated)
      _ -> :ok
    end)
  end

  def add_link(%Highlight{id: highlight_id}, node_id, link_type) do
    add_link(highlight_id, node_id, link_type)
  end

  @doc """
  Gets all links for a highlight.

  ## Examples

      iex> get_links(1)
      [%HighlightLink{}, ...]

  """
  def get_links(highlight_id) when is_integer(highlight_id) do
    alias Dialectic.Highlights.HighlightLink

    Repo.all(
      from l in HighlightLink,
        where: l.highlight_id == ^highlight_id,
        order_by: [asc: l.inserted_at]
    )
  end

  def get_links(%Highlight{id: highlight_id}) do
    get_links(highlight_id)
  end

  @doc """
  Gets links for a highlight filtered by type.

  ## Examples

      iex> get_links_by_type(1, "question")
      [%HighlightLink{}, ...]

  """
  def get_links_by_type(highlight_id, link_type) when is_integer(highlight_id) do
    alias Dialectic.Highlights.HighlightLink

    Repo.all(
      from l in HighlightLink,
        where: l.highlight_id == ^highlight_id and l.link_type == ^link_type,
        order_by: [asc: l.inserted_at]
    )
  end

  def get_links_by_type(%Highlight{id: highlight_id}, link_type) do
    get_links_by_type(highlight_id, link_type)
  end

  @doc """
  Checks if a highlight has a link of a specific type.

  ## Examples

      iex> has_link?(1, "explain")
      true

  """
  def has_link?(highlight_id, link_type) when is_integer(highlight_id) do
    alias Dialectic.Highlights.HighlightLink

    Repo.exists?(
      from l in HighlightLink,
        where: l.highlight_id == ^highlight_id and l.link_type == ^link_type
    )
  end

  def has_link?(%Highlight{id: highlight_id}, link_type) do
    has_link?(highlight_id, link_type)
  end

  @doc """
  Removes a link between a highlight and a node.

  ## Examples

      iex> remove_link(1, "node_123")
      {:ok, %HighlightLink{}}

  """
  def remove_link(highlight_id, node_id) when is_integer(highlight_id) do
    alias Dialectic.Highlights.HighlightLink

    case Repo.get_by(HighlightLink, highlight_id: highlight_id, node_id: node_id) do
      nil -> {:error, :not_found}
      link -> Repo.delete(link)
    end
  end

  def remove_link(%Highlight{id: highlight_id}, node_id) do
    remove_link(highlight_id, node_id)
  end

  @doc """
  Lists highlights with their links preloaded.

  Accepts the same criteria as `list_highlights/1`.

  ## Examples

      iex> list_highlights_with_links(mudg_id: "graph-title")
      [%Highlight{links: [%HighlightLink{}, ...]}, ...]

  """
  def list_highlights_with_links(criteria) do
    list_highlights(criteria)
    |> Repo.preload(:links)
  end

  @doc """
  Gets a highlight by selection range and node.

  Returns the highlight with links preloaded if found, otherwise nil.

  ## Examples

      iex> get_highlight_for_selection("graph_id", "node_123", 10, 50)
      %Highlight{links: [...]}

  """
  def get_highlight_for_selection(mudg_id, node_id, selection_start, selection_end, user_id) do
    query =
      from h in Highlight,
        where:
          h.mudg_id == ^mudg_id and
            h.node_id == ^node_id and
            h.selection_start == ^selection_start and
            h.selection_end == ^selection_end and h.created_by_user_id == ^user_id,
        limit: 1,
        preload: :links

    Repo.one(query)
  end

  @doc """
  Deletes a highlight.

  ## Examples

      iex> delete_highlight(highlight)
      {:ok, %Highlight{}}

      iex> delete_highlight(highlight)
      {:error, %Ecto.Changeset{}}

  """
  def delete_highlight(%Highlight{} = highlight) do
    Repo.delete(highlight)
    |> broadcast(:deleted)
  end

  @doc """
  Returns an `%Ecto.Changeset{}` for tracking highlight changes.

  ## Examples

      iex> change_highlight(highlight)
      %Ecto.Changeset{data: %Highlight{}}

  """
  def change_highlight(%Highlight{} = highlight, attrs \\ %{}) do
    Highlight.changeset(highlight, attrs)
  end
end
