defmodule DialecticWeb.LearningNavigationTest do
  use DialecticWeb.ConnCase, async: false

  import Phoenix.LiveViewTest
  import Dialectic.AccountsFixtures
  import Dialectic.LearningFixtures
  alias Dialectic.Learning

  setup :register_and_log_in_user

  test "a matching answer keeps its collection and filters through both grid views", %{
    conn: conn,
    user: user
  } do
    grid = learning_grid_fixture(user, %{is_public: false})
    {:ok, collection} = Learning.create_collection(user, %{name: "Economics"})
    {:ok, _} = Learning.add_grid(user, collection.id, grid.title)
    {:ok, _} = Dialectic.DbActions.Notes.add_note(grid.title, "1", user)

    params = %{
      collection: collection.id,
      saved: "bookmarks",
      q: "learning question",
      include_subfolders: true
    }

    {:ok, library, _} = live(conn, ~p"/my/learning?#{params}")
    match_selector = "#learning-grid-#{Base.url_encode64(grid.title, padding: false)}-match-0"
    path = href(library, match_selector)
    assert URI.decode_query(URI.parse(path).query)["node"] == "1"
    {:ok, reader, _} = live(conn, path)
    assert has_element?(reader, "#reader-header-close-link[aria-label='Back to Economics']")
    back = href(reader, "#reader-header-close-link")

    assert URI.decode_query(URI.parse(back).query) ==
             Map.new(params, fn {key, value} -> {to_string(key), to_string(value)} end)

    {:ok, editor, _} = live(conn, href(reader, "#reader-workspace-bar-graph"))
    assert href(editor, "#graph-header-close-link") == back
    {:ok, reader, _} = live(conn, href(editor, "#graph-workspace-bar-reader"))
    assert href(reader, "#reader-header-close-link") == back
    {:ok, returned, _} = live(conn, back)
    assert has_element?(returned, "#learning-filter-bookmarks[aria-current='page']")
    assert has_element?(returned, "#learning-search-input[value='learning question']")
    assert has_element?(returned, match_selector)
  end

  test "closing a grid defaults to community and rejects unsafe learning locations", %{
    conn: conn,
    user: user
  } do
    grid = learning_grid_fixture(user)
    {:ok, foreign} = Learning.create_collection(user_fixture(), %{name: "Private folder"})

    {:ok, direct_view, _} = live(conn, ~p"/g/#{grid.slug}")

    assert has_element?(
             direct_view,
             "#reader-header-close-link[aria-label='Back to Community']"
           )

    assert href(direct_view, "#reader-header-close-link") == "/community"

    for path <- [
          "https://example.com/my/learning",
          "//example.com/my/learning",
          "/users/log_out",
          "/my/learning?collection=#{foreign.id}"
        ] do
      {:ok, view, _} = live(conn, ~p"/g/#{grid.slug}?#{%{learning: path}}")
      assert has_element?(view, "#reader-header-close-link[aria-label='Back to Community']")
      assert href(view, "#reader-header-close-link") == "/community"
    end
  end

  test "home directs signed-in creation to My Learning and guests to signup", %{conn: conn} do
    {:ok, view, html} = live(conn, ~p"/")
    assert has_element?(view, "#home-hero-start-grid-link[href='/my/learning?new=true']")
    refute has_element?(view, "#new-idea-form")

    assert LazyHTML.from_document(html)
           |> LazyHTML.query("#desktop-new-grid-nav-link")
           |> LazyHTML.attribute("href") == ["/my/learning?new=true"]

    {:ok, private, _} = live(conn, ~p"/my/learning?new=true")
    assert has_element?(private, "#learning-new-grid-form-panel h2", "Create a grid")
    {:ok, _guest, html} = live(build_conn(), ~p"/")

    assert LazyHTML.from_document(html)
           |> LazyHTML.query("#desktop-new-grid-nav-link")
           |> LazyHTML.attribute("href") == []

    assert LazyHTML.from_document(html)
           |> LazyHTML.query("#global-sign-up-link")
           |> LazyHTML.attribute("href") == [
             "/users/register?return_to=%2Fmy%2Flearning%3Fnew%3Dtrue"
           ]
  end

  test "an authenticated resume restores the private question and detail without creating a grid",
       %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/my/learning?new=true&resume=grid")

    view
    |> element("#learning-new-grid-form")
    |> render_hook("restore_draft", %{content: "An unfinished question", mode: "expert"})

    assert has_element?(view, "#new-idea-input", "An unfinished question")
    assert has_element?(view, "#learning-new-grid-form[data-selected-mode='expert']")
    assert has_element?(view, "#learning-new-grid-form-answer-level-expert[checked]")

    assert has_element?(
             view,
             "#learning-new-grid-form-answer-level[data-prompt-mode='expert']"
           )

    assert has_element?(view, "#new-idea-create-submit", "Create a grid")
    refute Dialectic.DbActions.Graphs.get_graph_by_title("An unfinished question")

    assert {:error, {:redirect, %{to: "/users/log_in"}}} =
             live(build_conn(), ~p"/my/learning?new=true&resume=grid")
  end

  test "the header and account menu connect the main destinations without a reload", %{
    conn: conn,
    user: user
  } do
    {:ok, _} = Dialectic.Accounts.update_user_profile(user, %{username: "MainNav"})

    paths = [
      "/",
      "/features/ai-assistants",
      "/community",
      "/my/learning",
      "/u/MainNav",
      "/activity",
      "/users/settings",
      "/users/connections",
      "/intro/how",
      "/features/thinking-tools",
      "/intro/ai"
    ]

    for path <- paths do
      {:ok, _view, html} = live(conn, path)
      page = LazyHTML.from_document(html)

      for selector <- ~w(#community-nav-link #ai-assistants-nav-link #my-learning-nav-link
                         #desktop-new-grid-nav-link #account-profile-link #account-activity-link
                         #account-settings-link #account-connections-link #account-about-link
                         #account-guide-link #account-thinking-tools-link) do
        assert page |> LazyHTML.query(selector) |> LazyHTML.attribute("data-phx-link") == [
                 "redirect"
               ],
               "expected live navigation for #{selector} from #{path}"
      end

      assert page |> LazyHTML.query("#account-log-out-link") |> LazyHTML.attribute("data-method") ==
               ["delete"]
    end
  end

  test "private page mounts refuse guests even without the HTTP pipeline" do
    for view <- [
          DialecticWeb.LearningLive,
          DialecticWeb.UserSettingsLive,
          DialecticWeb.ActivityLive,
          DialecticWeb.ConnectionsLive
        ] do
      assert {:error, {:redirect, %{to: "/users/log_in"}}} = live_isolated(build_conn(), view)
    end
  end

  test "guest access retains login redirects and the original destination" do
    for path <- ~w(/my/learning /users/settings /activity /users/connections) do
      response = get(build_conn(), path)
      assert redirected_to(response) == "/users/log_in"
      assert get_session(response, :user_return_to) == path
    end

    {:ok, _, html} = live(build_conn(), "/intro/how")
    page = LazyHTML.from_document(html)

    assert page |> LazyHTML.query("#guide-nav-link") |> LazyHTML.attribute("data-phx-link") == [
             "redirect"
           ]

    assert page |> LazyHTML.query("#log-in-nav-link") |> LazyHTML.attribute("data-phx-link") == []

    assert page |> LazyHTML.query("#global-sign-up-link") |> LazyHTML.attribute("data-phx-link") ==
             []
  end

  test "community keeps learning and creation available without duplicate header actions", %{
    conn: conn
  } do
    {:ok, view, _} = live(conn, ~p"/community?category=all&search=remembered%20phrase")

    document = conn |> get(~p"/community") |> html_response(200) |> LazyHTML.from_document()

    assert document |> LazyHTML.query("#my-learning-nav-link") |> LazyHTML.attribute("href") == [
             "/my/learning"
           ]

    assert has_element?(view, "#community-contribute-create-grid[href='/my/learning?new=true']")
    refute has_element?(view, "#community-search-my-learning")
    refute has_element?(view, "#community-create-grid")
  end

  test "opening a grid from a filtered topic preserves the Community return in both views", %{
    conn: conn,
    user: user
  } do
    graph = learning_grid_fixture(user, %{title: "Orbital resonance", tags: ["Astronomy"]})

    {:ok, community, _html} = live(conn, ~p"/community?category=all&search=orbital")

    community
    |> element("#community-grid-#{graph.slug} [data-role='community-grid-meta'] a", "Astronomy")
    |> render_click()

    result_path = ~p"/community?category=all&search=orbital&tag=astronomy"
    assert_patch(community, result_path)

    {:ok, reader, _html} = live(conn, href(community, "#community-grid-#{graph.slug}-title"))
    assert href(reader, "#reader-header-close-link") == result_path

    {:ok, grid, _html} = live(conn, href(reader, "#reader-workspace-bar-graph"))
    assert has_element?(grid, "#cy[data-node='1']")
    assert href(grid, "#graph-header-close-link") == result_path
    assert href(grid, "#graph-workspace-bar-reader") =~ "node=1"
  end

  test "a public profile search survives switching between Document and Grid", %{
    conn: conn,
    user: user
  } do
    {:ok, owner} = Dialectic.Accounts.update_user_profile(user, %{username: "Navigator"})
    grid = learning_grid_fixture(owner, %{tags: ["science"]})
    origin = "/u/Navigator?q=learning&topic=science"
    {:ok, profile, _} = live(conn, origin)
    {:ok, reader, _} = live(conn, href(profile, "#profile-public-grid-row-#{grid.slug}-open"))
    assert has_element?(reader, "#reader-header-close-link[aria-label='Back to Navigator']")
    assert href(reader, "#reader-header-close-link") == origin
    {:ok, editor, _} = live(conn, href(reader, "#reader-workspace-bar-graph"))
    assert href(editor, "#graph-header-close-link") == origin
    {:ok, unsafe, _} = live(conn, ~p"/g/#{grid.slug}?#{%{profile: "//example.org/u/Navigator"}}")
    assert href(unsafe, "#reader-header-close-link") == "/community"
  end

  defp href(view, selector) do
    view
    |> element(selector)
    |> render()
    |> LazyHTML.from_fragment()
    |> LazyHTML.query(selector)
    |> LazyHTML.attribute("href")
    |> hd()
  end
end
