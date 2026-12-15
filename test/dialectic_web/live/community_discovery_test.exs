defmodule DialecticWeb.CommunityDiscoveryTest do
  use DialecticWeb.ConnCase, async: true
  import Phoenix.LiveViewTest
  import Dialectic.AccountsFixtures
  import Dialectic.GraphFixtures
  alias Dialectic.DbActions.Graphs
  alias Dialectic.GridActivity
  alias Dialectic.Repo

  defp node(id, kind, text, user) do
    %{
      "id" => to_string(id),
      "class" => kind,
      "content" => text,
      "user" => user.email,
      "deleted" => false,
      "compound" => false
    }
  end

  defp discussion(owner, title, nodes, options \\ %{}) do
    data = %{"nodes" => [node(1, "origin", title, owner) | nodes], "edges" => []}

    insert_graph(Map.merge(%{title: title, data: data}, options))
    |> Ecto.Changeset.change(user_id: owner.id, tags: ["Community", "Debate", "Society"])
    |> Repo.update!()
  end

  test "surfaces a participant’s question without exposing emails, deleted text or groups", %{
    conn: conn
  } do
    owner = user_fixture()
    participant = user_fixture()
    deleted = Map.put(node(5, "user", "Hidden perspective", owner), "deleted", true)
    group = Map.put(node(6, "question", "Not a question", owner), "compound", true)

    graph =
      discussion(owner, "Ideas about expertise", [
        node(2, "answer", "Example response from a model", owner),
        node(3, "question", "When does agreement become evidence of expertise?", participant),
        node(4, "user", "Another point from the owner", owner),
        deleted,
        group
      ])

    {:ok, view, _} = live(conn, ~p"/community")
    id = "#community-grid-#{graph.slug}"

    assert has_element?(
             view,
             "#community-spotlight #{id}-preview[href='/g/#{graph.slug}?node=3']",
             participant.username
           )

    assert has_element?(view, id <> "-preview", "When does agreement")
    assert has_element?(view, id, "2 contributors")
    assert has_element?(view, id, "4 ideas")
    assert has_element?(view, id, "1 question")
    assert has_element?(view, id, "1 thought")

    assert has_element?(
             view,
             "#{id} [aria-label='Contributor #{participant.username}'][href='/u/#{participant.username}']"
           )

    refute has_element?(view, id, participant.email)
    refute has_element?(view, id, "Hidden perspective")
    refute has_element?(view, id <> "-join")
    assert Graphs.browse_public_graphs(size: "small").total_count == 1
    assert Graphs.browse_public_graphs(size: "medium").total_count == 0
    {:ok, signed_in, _} = live(log_in_user(conn, participant), ~p"/community?category=all")

    assert has_element?(
             signed_in,
             "#{id}-join[href*='node=3'][href*='ask=true'][href*='community=']"
           )
  end

  test "the front page rechecks public visibility, content and counts before reuse" do
    owner = user_fixture()

    graph =
      discussion(owner, "A changing question", [node(2, "question", "Original question?", owner)])

    other = discussion(owner, "Another conversation", [])
    browse = fn -> Graphs.browse_public_graphs(category: "discover") end
    first = browse.()
    assert first.total_count == 2
    assert first == browse.()

    data = put_in(graph.data, ["nodes", Access.at(1), "content"], "Updated question?")
    graph = graph |> Ecto.Changeset.change(data: data) |> Repo.update!()
    assert Enum.any?(browse.().entries, &(&1.preview && &1.preview.text == "Updated question?"))

    graph |> Ecto.Changeset.change(is_public: false) |> Repo.update!()
    assert %{total_count: 1, entries: [entry]} = browse.()
    assert entry.id == other.title

    other |> Ecto.Changeset.change(is_deleted: true) |> Repo.update!()
    assert %{total_count: 0, entries: []} = browse.()
  end

  test "filtered and custom-sized requests never reuse the unfiltered landing page" do
    owner = user_fixture()
    for index <- 1..3, do: discussion(owner, "Topic #{index}", [])

    for category <- ["all", "discover"] do
      assert Graphs.browse_public_graphs(category: category).total_count == 3
      assert Graphs.browse_public_graphs(category: category, tag: "unrelated").entries == []
      assert Graphs.browse_public_graphs(category: category, size: "large").total_count == 0

      assert %{page_count: 3, entries: [_]} =
               Graphs.browse_public_graphs(category: category, page_size: 1)
    end
  end

  test "Discover interleaves creators across stable pages and Latest stays chronological" do
    owner = user_fixture()
    other = user_fixture()

    older =
      discussion(other, "Older question", [node(2, "user", "A thought", other)])
      |> Ecto.Changeset.change(inserted_at: ~U[2020-01-01 00:00:00Z])
      |> Repo.update!()

    for index <- 1..13, do: discussion(owner, "New conversation #{index}", [])
    first = Graphs.browse_public_graphs(category: "discover")
    second = Graphs.browse_public_graphs(category: "discover", page: 2)
    assert older.title in Enum.map(Enum.take(first.entries, 2), & &1.id)
    assert length(Enum.uniq_by(first.entries ++ second.entries, & &1.id)) == 14
    assert first.entries == Graphs.browse_public_graphs(category: "discover").entries
    refute older.title in Enum.map(Graphs.browse_public_graphs(category: "all").entries, & &1.id)
  end

  test "Active discussions deep-link to visible contributions and ignore unrelated edits", %{
    conn: conn
  } do
    owner = user_fixture()

    active =
      discussion(owner, "Conversation with activity", [
        node(2, "user", "What counts as evidence?", owner)
      ])

    stale =
      discussion(owner, "Removed discussion", [
        Map.put(node(2, "user", "Old thought", owner), "deleted", true)
      ])

    private =
      discussion(owner, "Private discussion", [node(2, "user", "Private thought", owner)], %{
        is_public: false
      })

    quiet = discussion(owner, "Just edited", [node(2, "answer", "An explanation", owner)])

    for g <- [active, stale, private],
        do: GridActivity.record_node_comment_created(g.title, owner, "2")

    {:ok, view, _} = live(conn, ~p"/community")
    view |> element("#community-format-active") |> render_click()

    assert has_element?(
             view,
             "#community-grid-#{active.slug}-activity[href*='node=2']",
             "Thought added"
           )

    assert has_element?(
             view,
             "#community-grid-#{active.slug}-preview",
             "What counts as evidence?"
           )

    for g <- [private, quiet, stale], do: refute(has_element?(view, "#community-grid-#{g.slug}"))
    view |> element("#community-format-all") |> render_click()
    assert has_element?(view, "#community-grid-#{quiet.slug}-preview", "AI response")
  end

  test "surprise uses a substantial public conversation and keeps the return location", %{
    conn: conn
  } do
    owner = user_fixture()

    nodes = [
      node(2, "answer", "Answer", owner),
      node(3, "question", "How does this work?", owner),
      node(4, "answer", "Follow-up", owner)
    ]

    selected = discussion(owner, "Substantial conversation", nodes, %{is_locked: true})
    discussion(owner, "Private conversation", nodes, %{is_public: false})
    discussion(owner, "Draft conversation", nodes, %{is_published: false})
    discussion(owner, "Removed conversation", nodes, %{is_deleted: true})
    discussion(owner, "Starter", Enum.take(nodes, 1))
    {:ok, view, _} = live(log_in_user(conn, owner), ~p"/community?category=all")
    refute has_element?(view, "#community-grid-#{selected.slug}-join")
    view |> element("#community-surprise") |> render_click()
    assert_redirect(view, "/g/#{selected.slug}?community=%2Fcommunity%3Fcategory%3Dall")
  end
end
