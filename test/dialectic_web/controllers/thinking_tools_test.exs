defmodule DialecticWeb.ThinkingToolsTest do
  use DialecticWeb.ConnCase, async: true

  test "public guide offers five closed goals with one starting tool each", %{conn: conn} do
    page =
      conn |> get(~p"/features/thinking-tools") |> html_response(200) |> LazyHTML.from_document()

    assert page |> LazyHTML.query("#thinking-tools-guide h1") |> Enum.count() == 1
    assert page |> LazyHTML.query("#thinking-goals > details") |> Enum.count() == 5
    assert page |> LazyHTML.query("#thinking-goals > details[open]") |> Enum.empty?()

    assert page |> LazyHTML.query("#thinking-tools-start") |> LazyHTML.attribute("href") ==
             ["/features/thinking-tools#explain"]

    assert page
           |> LazyHTML.query("#thinking-tools-jump-clarify .hero-light-bulb")
           |> Enum.count() == 1

    assert page |> LazyHTML.query("#says_who summary h3") |> LazyHTML.text() =~ "Source Check"
    assert page |> LazyHTML.query("#says_who summary .hero-user") |> Enum.count() == 1

    for group <- DialecticWeb.ThinkingTools.groups() do
      assert page |> LazyHTML.query("details##{group.id} > summary h2") |> Enum.count() == 1

      assert page |> LazyHTML.query("details##{group.id}") |> LazyHTML.attribute("name") ==
               ["thinking-goal"]

      [starting_tool | other_tools] = group.tools
      control = DialecticWeb.ThinkingTools.control(starting_tool.key)
      section_icon = LazyHTML.query(page, "#thinking-goals-#{group.id} h2 > span:first-child")

      assert section_icon |> LazyHTML.query(".#{control.icon}") |> Enum.count() == 1

      assert [icon_classes] = LazyHTML.attribute(section_icon, "class")
      assert icon_classes =~ DialecticWeb.ColUtils.tool_color_class(control.tone)

      assert page
             |> LazyHTML.query("##{group.id} #thinking-example-#{starting_tool.key}[open]")
             |> Enum.count() == 1

      for tool <- other_tools do
        assert page |> LazyHTML.query("#thinking-example-#{tool.key}[open]") |> Enum.empty?()
      end
    end

    for tool <- Dialectic.Integrations.ExplorationTools.catalog() do
      assert page |> LazyHTML.query("article##{tool.action} h3") |> Enum.count() == 1

      assert page |> LazyHTML.query("#thinking-example-#{tool.action} blockquote") |> Enum.count() ==
               1
    end

    assert page |> LazyHTML.query("#pros_cons") |> Enum.count() == 1
    assert page |> LazyHTML.query("#using-thinking-tools[open]") |> Enum.empty?()

    assert page |> LazyHTML.query("#thinking-tools-app-guide") |> LazyHTML.attribute("href") ==
             ["/intro/how#guide-critical-thinking-tools"]

    assert page |> LazyHTML.query("#thinking-tools-assistants") |> LazyHTML.attribute("href") ==
             ["/features/ai-assistants"]

    assert page
           |> LazyHTML.query("#thinking-tools-get-started-link")
           |> LazyHTML.attribute("href") ==
             [~p"/users/register?#{%{return_to: "/my/learning?new=true"}}"]
  end

  test "get started opens the grid form for signed-in readers", %{conn: conn} do
    user = Dialectic.AccountsFixtures.user_fixture()
    conn = conn |> log_in_user(user) |> get(~p"/features/thinking-tools")
    page = conn |> html_response(200) |> LazyHTML.from_document()

    assert [path] =
             page
             |> LazyHTML.query("#thinking-tools-get-started-link")
             |> LazyHTML.attribute("href")

    assert path == ~p"/my/learning?new=true"

    creation = conn |> recycle() |> get(path) |> html_response(200) |> LazyHTML.from_document()
    refute Enum.empty?(LazyHTML.query(creation, "#learning-new-grid-form"))
  end

  test "editorial mentions link directly to the tool guide", %{conn: conn} do
    guide = conn |> get(~p"/intro/how") |> html_response(200) |> LazyHTML.from_document()

    for tool <-
          ~w(clarify assumptions says_who steel_man counterexample who_disagrees implications blind_spots what_if synthesis learning_plan) do
      assert guide |> LazyHTML.query("a[href='/features/thinking-tools##{tool}']") |> Enum.count() >=
               1
    end

    assert DialecticWeb.ThinkingTools.href("ideas") == "/features/thinking-tools#related_ideas"
    assert DialecticWeb.ThinkingTools.href("pro") == "/features/thinking-tools#thesis"
    assert DialecticWeb.ThinkingTools.href("con") == "/features/thinking-tools#antithesis"
  end
end
