defmodule DialecticWeb.HomeLiveTest do
  use DialecticWeb.ConnCase, async: true

  alias Dialectic.Accounts
  import Dialectic.AccountsFixtures
  import Phoenix.LiveViewTest

  test "does not load Google Analytics in the initial document", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")

    refute html =~ "googletagmanager.com/gtag"
    assert html =~ "/assets/app.js"
  end

  test "links to the comparison index from the footer", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(view, "#home-footer-comparisons-link[href='/compare']")
  end

  test "introduces exploration before explaining how to remember and share an idea", %{
    conn: conn
  } do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(
             view,
             "#home > #home-hero + #home-grid-story + #home-learning-story + #home-community-story + footer"
           )

    assert has_element?(view, "#home-hero #home-hero-title", "AI conversations you can build on.")
    assert has_element?(view, "#home-hero #home-hero-background[fetchpriority='high']")
    assert has_element?(view, "#home-grid-story #home-example-video #home-example-video-play")
    assert has_element?(view, "#home-hero #home-grid-preview")
    assert has_element?(view, "#home-thinking-tools-link[href='/features/thinking-tools']")

    assert has_element?(
             view,
             "#home-grid-preview-answer mark",
             "every possible book of a fixed length"
           )

    assert has_element?(
             view,
             "#home-guide-thinking[href='/features/thinking-tools#learning_plan']"
           )

    assert has_element?(view, "#home-preview-note", "Your private note")

    for selector <- [
          "#home-hero #home-grid-preview",
          "#home-learning-story #home-library-preview"
        ] do
      assert has_element?(view, selector, "Borges and infinity")
    end

    assert has_element?(view, "#home-preview-bookmark", "The Library of Babel")
    assert has_element?(view, "#home-preview-highlight", "every possible book of a fixed length")
    assert has_element?(view, "#home-preview-collection", "Literature and maths")
    assert has_element?(view, "#home-preview-topic", "Infinity")
    assert has_element?(view, "#home-preview-search", "fixed length")
    assert has_element?(view, "#home-recall", "private note")
    assert has_element?(view, "#home-share", "a link to a grid or a highlighted passage")

    assert has_element?(
             view,
             "#home-example-grid-link[href='/community']",
             "Explore Community"
           )

    for tool <- ~w(clarify what_if related_ideas) do
      assert has_element?(view, "#home-tool-#{tool}[href='/features/thinking-tools##{tool}']")
    end
  end

  test "visitors can switch between a passage and the whole answer", %{conn: conn} do
    {:ok, view, _} = live(conn, ~p"/")
    assert has_element?(view, "#home-branch-passage[aria-pressed=true]")
    assert has_element?(view, "#home-example-reply[role=status]", "alphabet")
    view |> element("#home-branch-answer") |> render_click()
    assert has_element?(view, "#home-branch-passage[aria-pressed=false]")
    assert has_element?(view, "#home-branch-answer[aria-pressed=true]")
    assert has_element?(view, "#home-example-reply", "evidence")
    view |> element("#home-branch-passage") |> render_click()
    assert has_element?(view, "#home-example-reply", "alphabet")
    assert has_element?(view, "#home-hero-sign-up-link")
  end

  test "Community offers public questions from different creators and excludes hidden grids", %{
    conn: conn
  } do
    import Dialectic.LearningFixtures
    user = user_fixture()
    other = user_fixture()

    for n <- 1..4,
        do: learning_grid_fixture(user, %{title: "What happens if we change assumption #{n}?"})

    different =
      learning_grid_fixture(other, %{
        title: "How do birds navigate?",
        inserted_at: ~U[2021-01-01 12:00:00Z]
      })

    for attr <- [:is_public, :is_published, :is_deleted] do
      learning_grid_fixture(user_fixture(), %{
        attr => attr == :is_deleted,
        title: "Hidden question about #{attr}?"
      })
    end

    {:ok, view, _} = live(conn, ~p"/")

    assert has_element?(
             view,
             "#home-question-#{different.slug}[href='https://rationalgrid.ai/g/#{different.slug}?node=1&community=%2Fcommunity']",
             different.title
           )

    assert has_element?(view, "#home-community-questions > a:nth-child(3)")

    refute has_element?(
             view,
             "#home-community-questions a:not([href^='https://rationalgrid.ai/g/'])"
           )

    refute has_element?(view, "#home-community-questions > a:nth-child(4)")
    refute has_element?(view, "#home-community-questions", "Hidden question")
  end

  test "homepage examples and images resolve on the deployment host for visitors and members", %{
    conn: conn
  } do
    user = user_fixture()

    grid =
      Dialectic.LearningFixtures.learning_grid_fixture(user, %{
        title: "How do we remember a question?"
      })

    for session <- [conn, log_in_user(conn, user)] do
      {:ok, view, _} = live(session, ~p"/")
      view |> element("#home-branch-answer") |> render_click()

      page = view |> render() |> LazyHTML.from_fragment()
      links = page |> LazyHTML.query("#home section a[href]") |> LazyHTML.attribute("href")
      images = page |> LazyHTML.query("#home img[src]") |> LazyHTML.attribute("src")

      sources =
        page
        |> LazyHTML.query("#home img[srcset]")
        |> LazyHTML.attribute("srcset")
        |> Enum.flat_map(&String.split(&1, ","))
        |> Enum.map(fn src -> src |> String.split() |> hd() end)

      assert "https://rationalgrid.ai/g/#{grid.slug}?node=1&community=%2Fcommunity" in links
      refute has_element?(view, "#home-community-questions a[data-phx-link]")
      assert "/community" in links
      assert images != []
      assert sources != []

      for path <- links ++ images ++ sources do
        assert %URI{scheme: "https", host: "rationalgrid.ai", port: 443} =
                 URI.merge("https://rationalgrid.ai/", path)
      end
    end
  end

  test "links to the six social channels in the footer", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    for {id, url} <- [
          {"youtube", "https://www.youtube.com/channel/UC5PU0sHtxIyvStCVFHoFE-g"},
          {"instagram", "https://instagram.com/rationalgrid.ai"},
          {"tiktok", "https://tiktok.com/@rationalgrid"},
          {"linkedin", "https://www.linkedin.com/company/112287990"},
          {"facebook", "https://facebook.com/1148559478344903"},
          {"x", "https://twitter.com/TJCBerman"}
        ] do
      assert has_element?(
               view,
               "footer #home-social-links #home-social-#{id}[href='#{url}'][target='_blank'][rel='noopener noreferrer']"
             )
    end
  end

  test "visitors can create a free account or open Community from the homepage", %{conn: conn} do
    {:ok, view, _html} = live(conn, ~p"/")

    assert has_element?(
             view,
             "#start-here #home-hero-sign-up-link[href='/users/register?return_to=%2Fmy%2Flearning%3Fnew%3Dtrue'][data-preserve-auth-return='false']",
             "Create a free account"
           )

    assert has_element?(view, "#home-example-grid-link[href='/community']")
    assert has_element?(view, "#home-start-learning-link[href^='/users/register?return_to=']")
    assert has_element?(view, "#home-footer-guide-link[href='/intro/how']")
    assert has_element?(view, "#home-footer-ai-link[href='/intro/ai#faqs']", "FAQs")
    assert has_element?(view, "#home-hero-community[href='/community']")
    assert has_element?(view, "#home-privacy", "private")
    refute has_element?(view, "#home-my-learning-link")
  end

  test "signed-in users can create a private grid or open My Learning", %{conn: conn} do
    {:ok, view, _html} = conn |> log_in_user(user_fixture()) |> live(~p"/")

    assert has_element?(
             view,
             "#start-here #home-hero-start-grid-link[href='/my/learning?new=true']"
           )

    assert has_element?(view, "#home-my-learning-link[href='/my/learning']")
    assert has_element?(view, "#home-hero-learning[href='/my/learning']")
    refute has_element?(view, "#home-hero-sign-up-link")
  end

  test "publishes organization and free software application structured data", %{conn: conn} do
    {:ok, _view, html} = live(conn, ~p"/")

    json_ld =
      html
      |> LazyHTML.from_fragment()
      |> LazyHTML.filter(~s(script[type="application/ld+json"]))
      |> LazyHTML.text()
      |> Jason.decode!()

    assert json_ld["@context"] == "https://schema.org"
    entities = Map.new(json_ld["@graph"], &{&1["@type"], &1})

    assert entities["Organization"]["name"] == "RationalGrid"
    assert entities["Organization"]["url"] == DialecticWeb.Endpoint.url()
    assert entities["SoftwareApplication"]["description"] =~ "My Learning"
    assert entities["SoftwareApplication"]["isAccessibleForFree"] == true
    assert entities["SoftwareApplication"]["offers"]["price"] == "0.00"
    refute Map.has_key?(entities, "FAQPage")
  end

  test "existing prompt links move to My Learning with the question", %{conn: conn} do
    assert {:error, {:live_redirect, %{to: path}}} =
             live(conn, ~p"/?initial_prompt=Why%20do%20habits%20persist%3F&focus=grid#start-here")

    assert URI.parse(path).path == "/my/learning"

    assert URI.decode_query(URI.parse(path).query) == %{
             "new" => "true",
             "initial_prompt" => "Why do habits persist?"
           }
  end

  test "logged in users find profile and settings together in Account", %{conn: conn} do
    user = user_fixture()
    {:ok, user} = Accounts.update_user_profile(user, %{username: "headerprofile"})

    html =
      conn
      |> log_in_user(user)
      |> get(~p"/")
      |> html_response(200)

    document = LazyHTML.from_document(html)

    assert document
           |> LazyHTML.query("#site-navigation.daisy-navbar #account-menu .daisy-menu")
           |> Enum.count() == 1

    assert document
           |> LazyHTML.query("#account-menu #account-profile-link")
           |> LazyHTML.attribute("href") == ["/u/headerprofile"]

    assert document
           |> LazyHTML.query("#account-menu #account-settings-link")
           |> LazyHTML.attribute("href") == ["/users/settings"]

    assert document |> LazyHTML.query("#site-navigation-links > a") |> LazyHTML.attribute("id") ==
             [
               "my-learning-nav-link",
               "community-nav-link",
               "ai-assistants-nav-link",
               "desktop-new-grid-nav-link"
             ]

    assert document |> LazyHTML.query("#account-curate-link") |> LazyHTML.attribute("href") == []
  end
end
