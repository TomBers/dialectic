defmodule DialecticWeb.LearningLibraryTest do
  use DialecticWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import Dialectic.AccountsFixtures
  import Dialectic.LearningFixtures
  alias Dialectic.{Learning, ReadingPositions, Repo}
  alias Dialectic.Highlights.Highlight

  setup :register_and_log_in_user

  defp highlight(user, grid, text) do
    Repo.insert!(%Highlight{
      mudg_id: grid.title,
      node_id: "1",
      text_source_type: "node",
      selection_start: 0,
      selection_end: String.length(text),
      selected_text_snapshot: text,
      created_by_user_id: user.id
    })
  end

  defp key(grid), do: "learning-grid-" <> Base.url_encode64(grid.title, padding: false)

  test "unfiled includes automatic topics and files the selected grids in a new collection", %{
    conn: conn,
    user: user
  } do
    first = learning_grid_fixture(user, %{tags: ["philosophy"]})
    second = learning_grid_fixture(user, %{tags: ["philosophy"]})
    third = learning_grid_fixture(user)
    {:ok, view, _} = live(conn, ~p"/my/learning")
    assert has_element?(view, "#learning-count-unfiled", "3")
    view |> element("#learning-filter-unfiled") |> render_click()
    assert has_element?(view, "##{key(first)}-select")
    selected = %{"selection" => %{key(first) => "true", key(second) => "true"}}
    view |> form("#learning-selection", selected) |> render_change()
    assert has_element?(view, "#learning-organise-selected:not([disabled])")
    view |> form("#learning-selection", selected) |> render_submit()
    assert has_element?(view, "#learning-file-new[open]")
    view |> form("#learning-file-new-form", filing: %{name: "Essay ideas"}) |> render_submit()
    refute has_element?(view, "#learning-organise-modal")
    assert has_element?(view, "#learning-count-unfiled", "1")
    assert has_element?(view, "##{key(third)}")
    refute has_element?(view, "##{key(first)}")
    collection = Enum.find(Learning.list_collections(user), &(&1.name == "Essay ideas"))
    assert collection.grid_count == 2
    assert Enum.any?(Learning.list_collections(user), &(&1.origin == :tags && &1.grid_count == 2))
    view |> element("#collections-#{collection.id}") |> render_click()
    assert has_element?(view, "##{key(second)}")
    refute has_element?(view, "#learning-filter-unfiled")
  end

  test "bulk filing is atomic if a grid is inaccessible", %{user: user} do
    mine = learning_grid_fixture(user)
    private = learning_grid_fixture(user_fixture(), %{is_public: false})

    assert {:error, :not_found} =
             Learning.create_and_file(user, %{name: "Not created"}, [mine.title, private.title])

    assert Learning.list_collections(user) == []
  end

  test "a recent reading position and saved passage link to the original context", %{
    conn: conn,
    user: user
  } do
    data = %{
      "nodes" => [%{"id" => "2", "class" => "answer", "content" => "A second idea"}],
      "edges" => []
    }

    grid = learning_grid_fixture(user, %{data: data})
    saved = learning_grid_fixture(user_fixture())
    passage = highlight(user, saved, "A sentence worth keeping")
    ReadingPositions.remember(user, grid.title, "2")
    {:ok, view, _} = live(conn, ~p"/my/learning")

    assert has_element?(
             view,
             "#learning-resume[href*='node=2'][href*='learning=']",
             "A second idea"
           )

    assert has_element?(
             view,
             "#learning-revisit[href*='highlight=#{passage.id}']",
             passage.selected_text_snapshot
           )

    Repo.update!(Ecto.Changeset.change(saved, is_public: false))
    {:ok, view, _} = live(conn, ~p"/my/learning")
    refute has_element?(view, "#learning-revisit")
    assert has_element?(view, "#learning-count-highlights", "0")
  end

  test "a personal note can be edited, searched and cleared only by its owner", %{
    conn: conn,
    user: user
  } do
    grid = learning_grid_fixture(user)
    passage = highlight(user, grid, "An idea")
    other = highlight(user_fixture(), grid, "Another idea")
    {:ok, view, _} = live(conn, ~p"/my/learning?saved=highlights")
    render_click(view, "edit_highlight", %{"id" => other.id})
    refute has_element?(view, "#learning-note-modal")
    view |> element("#learning-highlight-#{passage.id}-edit") |> render_click()

    view
    |> form("#learning-note-form", highlight: %{note: "Check the counterexample"})
    |> render_submit()

    assert has_element?(
             view,
             "#learning-highlight-#{passage.id}-note",
             "Check the counterexample"
           )

    view |> form("#learning-search", q: "counterexample") |> render_change()
    assert has_element?(view, "##{key(grid)}-matches", "counterexample")
    view |> element("#learning-highlight-#{passage.id}-edit") |> render_click()
    view |> form("#learning-note-form", highlight: %{note: ""}) |> render_submit()
    refute has_element?(view, "##{key(grid)}")
    view |> element("#learning-clear-search") |> render_click()
    assert has_element?(view, "#learning-highlight-#{passage.id}-edit")
    assert is_nil(Repo.get!(Highlight, passage.id).note)
    assert is_nil(Repo.get!(Highlight, other.id).note)
  end

  test "sort and search preserve each other and the return link", %{conn: conn, user: user} do
    a = learning_grid_fixture(user, %{title: "Amazing ideas"})
    z = learning_grid_fixture(user, %{title: "Zebra ideas"})
    ReadingPositions.remember(user, z.title, "2")
    {:ok, view, _} = live(conn, ~p"/my/learning")
    view |> form("#learning-sort", sort: "title") |> render_change()
    view |> form("#learning-search", q: "ideas") |> render_change()
    assert has_element?(view, "##{key(a)}:first-of-type")
    assert has_element?(view, "##{key(a)}-open[href*='sort%3Dtitle']")
    view |> form("#learning-sort", sort: "opened") |> render_change()
    assert has_element?(view, "##{key(z)}:first-of-type")
    assert has_element?(view, "#learning-search-input[value='ideas']")
  end
end
