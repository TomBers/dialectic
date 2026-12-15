defmodule Dialectic.DbActions.GraphsTest do
  use DialecticWeb.ConnCase, async: false

  alias Dialectic.DbActions.Graphs
  alias Dialectic.Accounts.Graph
  alias Dialectic.Repo

  import Dialectic.AccountsFixtures

  defp unique_title(prefix \\ "graph") do
    "#{prefix}-#{System.unique_integer([:positive])}"
  end

  defp insert_graph!(title, user \\ nil) do
    {:ok, graph} = Graphs.create_new_graph(title, user)
    graph
  end

  defp build_nodes(count) do
    for i <- 1..count do
      %{
        "id" => "#{i}",
        "content" => "## Node #{i}",
        "class" => if(i == 1, do: "origin", else: "answer"),
        "user" => "",
        "parent" => if(i == 1, do: nil, else: "#{i - 1}"),
        "noted_by" => [],
        "deleted" => false,
        "compound" => false
      }
    end
  end

  defp insert_graph_with_nodes!(title, opts \\ []) do
    node_count = Keyword.get(opts, :node_count, 4)
    is_public = Keyword.get(opts, :is_public, true)
    is_published = Keyword.get(opts, :is_published, true)

    {:ok, graph} =
      %Graph{}
      |> Graph.changeset(%{
        title: title,
        data: %{"nodes" => build_nodes(node_count), "edges" => []},
        is_public: is_public,
        is_locked: false,
        is_deleted: false,
        is_published: is_published
      })
      |> Repo.insert()

    graph
  end

  describe "private_copy/2" do
    test "accepts a legacy public graph with a null deletion flag but rejects a deleted graph" do
      user = user_fixture()
      source = Dialectic.GraphFixtures.insert_graph(%{title: unique_title(), is_deleted: nil})
      assert is_nil(Graphs.get_graph_by_title(source.title).is_deleted)
      assert {:ok, %Graph{is_public: false}} = Graphs.private_copy(source.title, user)

      source |> Ecto.Changeset.change(is_deleted: true) |> Repo.update!()
      assert {:error, :unavailable} = Graphs.private_copy(source.title, user)
    end

    test "omits deleted and compound nodes and their edges for both string and boolean flags" do
      [root, answer, a, b, c, d] = build_nodes(6)

      nodes = [
        root,
        %{answer | "deleted" => "false", "compound" => "false"},
        %{a | "deleted" => "true"},
        %{b | "compound" => "true"},
        %{c | "deleted" => true},
        %{d | "compound" => true}
      ]

      edges =
        for {from, to} <- [{"1", "2"}, {"2", "3"}, {"4", "2"}, {"1", "5"}, {"6", "1"}] do
          %{"data" => %{"source" => from, "target" => to, "id" => "#{from}_#{to}"}}
        end

      source =
        Dialectic.GraphFixtures.insert_graph(%{
          title: unique_title(),
          data: %{"nodes" => nodes, "edges" => edges}
        })

      assert {:ok, copy} = Graphs.private_copy(source.title, user_fixture())
      assert Enum.map(copy.data["nodes"], & &1["id"]) == ["1", "2"]
      assert copy.data["edges"] == [hd(edges)]
    end
  end

  describe "create_new_graph/2" do
    test "creates a graph with defaults and an origin node" do
      title = unique_title()
      {:ok, graph} = Graphs.create_new_graph(title)

      assert %Graph{title: ^title} = graph
      assert graph.is_public == true
      assert graph.is_locked == false
      assert graph.is_deleted == false
      assert graph.is_published == true

      nodes = graph.data["nodes"]
      assert is_list(nodes)
      assert length(nodes) == 1

      first_node = hd(nodes)
      assert is_map(first_node)
      assert first_node["class"] == "origin"
      assert first_node["content"] == "## " <> title
    end

    test "sets user_id when a user is provided" do
      user = user_fixture()
      title = unique_title("with-user")
      {:ok, graph} = Graphs.create_new_graph(title, user)
      assert graph.user_id == user.id
    end

    test "inserts private grids with an owner and preserves privacy after a title collision" do
      owner = user_fixture()
      title = unique_title("private")
      {:ok, public} = Graphs.create_new_graph(title, owner)

      assert {:ok, private} =
               Graphs.create_unique_graph(title, owner, "expert", is_public: false)

      refute private.is_public
      refute Repo.reload!(private).is_public
      assert private.user_id == owner.id
      assert private.title != public.title
      assert Repo.reload!(public).is_public
      assert Graphs.all_graphs_with_notes(private.title) == []
    end

    test "cannot create an ownerless private grid" do
      title = unique_title("ownerless")

      assert {:error, changeset} =
               Graphs.create_new_graph(title, nil, "high_school", is_public: false)

      assert Keyword.has_key?(changeset.errors, :user_id)
      refute Graphs.get_graph_by_title(title)
    end

    test "rejects missing visibility rather than inserting a graph with ambiguous access" do
      for owner <- [nil, user_fixture()], visibility <- [nil, ""] do
        title = unique_title("missing-visibility")

        assert {:error, changeset} =
                 Graphs.create_new_graph(title, owner, "high_school", is_public: visibility)

        assert {_message, validation: :required} = Keyword.fetch!(changeset.errors, :is_public)
        refute Graphs.get_graph_by_title(title)
      end
    end
  end

  describe "get_graph_by_title/1" do
    test "returns the graph when it exists" do
      title = unique_title("get")
      insert_graph!(title)
      assert %Graph{title: ^title} = Graphs.get_graph_by_title(title)
    end

    test "returns nil when the graph does not exist" do
      refute Graphs.get_graph_by_title("no-such-title-#{System.unique_integer([:positive])}")
    end
  end

  describe "save_graph/2" do
    test "updates data for an existing graph" do
      title = unique_title("save")
      insert_graph!(title)

      new_data = %{"nodes" => [], "edges" => []}
      assert {:ok, %Graph{} = updated} = Graphs.save_graph(title, new_data)
      assert updated.data == new_data
    end

    test "returns {:error, :not_found} when graph is missing" do
      assert {:error, :not_found} =
               Graphs.save_graph("missing-#{System.unique_integer([:positive])}", %{})
    end
  end

  describe "toggle_graph_locked/2" do
    test "flips is_locked flag" do
      title = unique_title("toggle-lock")
      user = user_fixture()
      graph = insert_graph!(title, user)
      assert graph.is_locked == false

      {:ok, updated} = Graphs.toggle_graph_locked(graph, user)
      assert updated.is_locked

      # Flip back for completeness
      {:ok, updated_again} = Graphs.toggle_graph_locked(updated, user)
      refute updated_again.is_locked
    end
  end

  describe "toggle_graph_public/2" do
    test "flips is_public flag" do
      title = unique_title("toggle-public")
      user = user_fixture()
      graph = insert_graph!(title, user)
      assert graph.is_public == true

      {:ok, updated} = Graphs.toggle_graph_public(graph, user)
      refute updated.is_public

      {:ok, updated_again} = Graphs.toggle_graph_public(updated, user)
      assert updated_again.is_public
    end
  end

  test "access settings reject non-owners and anonymous users at the database boundary" do
    owner = user_fixture()
    graph = insert_graph!(unique_title("access"), owner)

    for user <- [nil, user_fixture()] do
      assert {:error, :forbidden} = Graphs.toggle_graph_locked(graph, user)
      assert {:error, :forbidden} = Graphs.toggle_graph_public(graph, user)
    end

    stored = Repo.reload!(graph)
    assert stored.is_public
    refute stored.is_locked
  end

  describe "list_graphs/0" do
    test "returns all graphs" do
      title1 = unique_title("list-a")
      title2 = unique_title("list-b")
      g1 = insert_graph!(title1)
      g2 = insert_graph!(title2)

      titles =
        Graphs.list_graphs()
        |> Enum.map(& &1.title)

      assert title1 in titles
      assert title2 in titles
      # basic sanity
      assert Enum.any?(titles)
      assert Enum.uniq(titles) == titles
      assert Enum.member?(titles, g1.title)
      assert Enum.member?(titles, g2.title)
    end
  end

  describe "all_graphs_with_notes/1" do
    test "returns only published graphs with counts and supports search filtering" do
      # Create two published graphs with >= 4 nodes (minimum for recent graphs)
      pub_title1 = unique_title("pub-one")
      pub_title2 = unique_title("pub-two")
      g1 = insert_graph_with_nodes!(pub_title1)
      g2 = insert_graph_with_nodes!(pub_title2)

      # Create an unpublished graph (should be excluded)
      unpub_title = unique_title("unpub")

      insert_graph_with_nodes!(unpub_title, is_published: false)

      # 1) No search term: should include only published graphs and counts should be 0
      results = Graphs.all_graphs_with_notes("")
      result_titles = Enum.map(results, fn {g, _count, _author} -> g.title end)

      assert g1.title in result_titles
      assert g2.title in result_titles
      refute unpub_title in result_titles

      Enum.each(results, fn {_g, count, _author} -> assert count == 0 end)

      # 2) Search term matches only one of the published graphs
      only_one =
        Graphs.all_graphs_with_notes("pub-one")
        |> Enum.map(fn {g, c, _author} -> {g.title, c} end)

      assert only_one == [{pub_title1, 0}]
    end

    test "explicit title search includes matching grids below the recent-feed node minimum" do
      title = unique_title("Freud and the unconscious")
      insert_graph_with_nodes!(title, node_count: 1)

      recent_titles =
        Graphs.all_graphs_with_notes("")
        |> Enum.map(fn {graph, _count, _author} -> graph.title end)

      search_titles =
        Graphs.all_graphs_with_notes("Freud")
        |> Enum.map(fn {graph, _count, _author} -> graph.title end)

      refute title in recent_titles
      assert title in search_titles
    end

    test "excludes private graphs" do
      public_title = unique_title("public-graph")
      private_title = unique_title("private-graph")

      insert_graph_with_nodes!(public_title)

      # Insert private graph with >= 4 nodes
      insert_graph_with_nodes!(private_title, is_public: false)

      results = Graphs.all_graphs_with_notes("")
      result_titles = Enum.map(results, fn {g, _count, _author} -> g.title end)

      assert public_title in result_titles
      refute private_title in result_titles
    end
  end

  describe "list_popular_tags/1" do
    test "normalizes case and spaces, skips blanks, and counts each grid once" do
      user = user_fixture()
      first = Dialectic.GraphFixtures.insert_graph(%{title: unique_title("normalized-tags-1")})
      second = Dialectic.GraphFixtures.insert_graph(%{title: unique_title("normalized-tags-2")})

      first
      |> Ecto.Changeset.change(
        user_id: user.id,
        tags: ["Sociology", "sociology", " Sociology ", "", " "]
      )
      |> Repo.update!()

      second |> Ecto.Changeset.change(user_id: user.id, tags: [" sociology "]) |> Repo.update!()

      assert [{label, 2}] = Graphs.list_all_tags()
      assert Graphs.normalize_tag(label) == "sociology"

      assert Graphs.list_graphs_by_tag(" SOCIOLOGY ", nil)
             |> Enum.map(fn {graph, _} -> graph.title end)
             |> Enum.sort() == Enum.sort([first.title, second.title])
    end

    test "returns aggregated tag counts" do
      user = user_fixture()
      title1 = unique_title("tags-1")
      title2 = unique_title("tags-2")
      title3 = unique_title("tags-3")

      {:ok, g1} = Graphs.create_new_graph(title1, user)
      {:ok, _} = Graphs.update_tags(g1, ["elixir", "phoenix"])

      {:ok, g2} = Graphs.create_new_graph(title2, user)
      {:ok, _} = Graphs.update_tags(g2, ["phoenix", "liveview"])

      {:ok, g3} = Graphs.create_new_graph(title3, user)
      {:ok, _} = Graphs.update_tags(g3, ["phoenix"])

      results = Graphs.list_popular_tags()

      assert {"phoenix", 3} in results
      assert {"elixir", 1} in results
      assert {"liveview", 1} in results
    end
  end
end
