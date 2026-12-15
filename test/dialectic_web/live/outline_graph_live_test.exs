defmodule DialecticWeb.OutlineGraphLiveTest do
  use DialecticWeb.ConnCase, async: false

  alias Dialectic.DbActions.Notes
  alias Dialectic.Follows
  alias Dialectic.Highlights

  import Dialectic.AccountsFixtures
  import Dialectic.GraphFixtures
  import Phoenix.LiveViewTest

  defp sample_graph_data do
    %{
      "nodes" => [
        %{
          "id" => "1",
          "content" => "# Collective unconscious",
          "class" => "origin",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "2",
          "content" => "What makes it different from personal memory?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "3",
          "content" =>
            "It describes inherited symbolic patterns rather than individual recollection.",
          "class" => "answer",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false,
          "response_level" => "expert"
        },
        %{
          "id" => "4",
          "content" => "Could archetypes be explained biologically?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "5",
          "content" =>
            "Maybe partially, but the concept also depends on culture and interpretation.",
          "class" => "synthesis",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        }
      ],
      "edges" => [
        %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}},
        %{"data" => %{"id" => "2_3", "source" => "2", "target" => "3"}},
        %{"data" => %{"id" => "2_4", "source" => "2", "target" => "4"}},
        %{"data" => %{"id" => "4_5", "source" => "4", "target" => "5"}}
      ]
    }
  end

  defp long_title_graph_data do
    %{
      "nodes" => [
        %{
          "id" => "1",
          "content" => "# Root prompt",
          "class" => "origin",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "2",
          "content" =>
            "Please explain in detail how modern genetics and epigenetic memory might provide a physical mechanism for the transmission of Jungian archetypes across generations?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        }
      ],
      "edges" => [
        %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}}
      ]
    }
  end

  defp highlight_graph_data do
    %{
      "nodes" => [
        %{
          "id" => "1",
          "content" => "# Collective unconscious",
          "class" => "origin",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "2",
          "content" => "Could archetypes be explained biologically?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "3",
          "content" =>
            "It describes inherited symbolic patterns rather than individual recollection.",
          "class" => "answer",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "4",
          "content" => "Could archetypes be explained biologically?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "5",
          "content" =>
            "# Biological and cultural\nMaybe partially, but the concept also depends on culture and interpretation.",
          "class" => "synthesis",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        }
      ],
      "edges" => [
        %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}},
        %{"data" => %{"id" => "2_3", "source" => "2", "target" => "3"}},
        %{"data" => %{"id" => "2_4", "source" => "2", "target" => "4"}},
        %{"data" => %{"id" => "4_5", "source" => "4", "target" => "5"}}
      ]
    }
  end

  defp source_text_graph_data do
    %{
      "nodes" => [
        %{
          "id" => "1",
          "content" => "# Shared memory",
          "class" => "origin",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "2",
          "content" => "How does culture shape archetypes?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "3",
          "content" => "Culture gives those patterns symbols and stories.",
          "class" => "answer",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "4",
          "content" => "Could biology still matter?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false,
          "source_text" =>
            "A laboratory paper mentions synaptic tagging and epigenetic priming in memory formation."
        }
      ],
      "edges" => [
        %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}},
        %{"data" => %{"id" => "2_3", "source" => "2", "target" => "3"}},
        %{"data" => %{"id" => "2_4", "source" => "2", "target" => "4"}}
      ]
    }
  end

  defp shared_leaf_graph_data do
    %{
      "nodes" => [
        %{
          "id" => "1",
          "content" => "# Shared leaf root",
          "class" => "origin",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "2",
          "content" => "Where should this argument split?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "3",
          "content" => "First branch",
          "class" => "answer",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "4",
          "content" => "Second branch",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "5",
          "content" => "# Shared endpoint\nBoth branches eventually arrive here.",
          "class" => "synthesis",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "6",
          "content" => "Second branch detail",
          "class" => "answer",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        }
      ],
      "edges" => [
        %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}},
        %{"data" => %{"id" => "2_3", "source" => "2", "target" => "3"}},
        %{"data" => %{"id" => "2_4", "source" => "2", "target" => "4"}},
        %{"data" => %{"id" => "3_5", "source" => "3", "target" => "5"}},
        %{"data" => %{"id" => "4_6", "source" => "4", "target" => "6"}},
        %{"data" => %{"id" => "6_5", "source" => "6", "target" => "5"}}
      ]
    }
  end

  defp deeply_nested_graph_data do
    %{
      "nodes" => [
        %{
          "id" => "1",
          "content" => "# Root",
          "class" => "origin",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "2",
          "content" => "Where should the argument split?",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "3",
          "content" => "Short branch",
          "class" => "answer",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "4",
          "content" => "Deep branch start",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "5",
          "content" => "Deep branch level two",
          "class" => "answer",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "6",
          "content" => "Deep branch level three",
          "class" => "question",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "7",
          "content" => "Deep branch leaf",
          "class" => "synthesis",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        }
      ],
      "edges" => [
        %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}},
        %{"data" => %{"id" => "2_3", "source" => "2", "target" => "3"}},
        %{"data" => %{"id" => "2_4", "source" => "2", "target" => "4"}},
        %{"data" => %{"id" => "4_5", "source" => "4", "target" => "5"}},
        %{"data" => %{"id" => "5_6", "source" => "5", "target" => "6"}},
        %{"data" => %{"id" => "6_7", "source" => "6", "target" => "7"}}
      ]
    }
  end

  defp create_graph(data \\ sample_graph_data()) do
    unique = System.unique_integer([:positive])

    insert_graph(%{
      title: "Outline Graph Test #{unique}",
      data: data
    })
  end

  test "reader shows source status only for answers with recorded source links", %{conn: conn} do
    data = sample_graph_data()

    nodes =
      Enum.map(data["nodes"], fn
        %{"id" => "3"} = node ->
          Map.put(node, "grounding_metadata", %{
            "google" => %{
              "groundingChunks" => [
                %{"web" => %{"uri" => "https://example.org/study", "title" => "Study"}}
              ]
            }
          })

        node ->
          node
      end)

    graph = create_graph(%{data | "nodes" => nodes})
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=3")

    assert has_element?(
             view,
             "#reader-source-status-3[data-source-status='links_returned']",
             "1 source link returned"
           )

    assert has_element?(view, "#reader-source-status-3", "not been independently verified")
    refute has_element?(view, "#reader-source-status-2")
    {:ok, other_view, _} = live(conn, ~p"/g/#{graph.slug}?node=5")
    refute has_element?(other_view, "#reader-source-status-5")
  end

  test "joining a linked question targets the question even when it has an answer", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(log_in_user(conn, user_fixture()), ~p"/g/#{graph.slug}?node=2&ask=true")
    assert has_element?(view, "#reader-answer-drawer-2 textarea")
    refute has_element?(view, "#reader-answer-drawer-3 textarea")
    assert_push_event(view, "focus_reader_composer", %{id: "2"})
  end

  test "follow-up action opens and focuses the existing answer composer", %{conn: conn} do
    data =
      update_in(sample_graph_data(), ["nodes"], fn nodes ->
        Enum.map(nodes, fn
          %{"id" => "2"} = node ->
            Map.put(node, "content", "Which evidence would change your mind? Compare both sides.")

          node ->
            node
        end)
      end)

    graph = create_graph(data)
    {:ok, view, _} = live(log_in_user(conn, user_fixture()), ~p"/g/#{graph.slug}")
    refute has_element?(view, "#reading-node-2 > button")
    refute has_element?(view, "#reader-node-actions-2")
    assert has_element?(view, "#reading-node-2[data-reading-kind='question']")
    assert has_element?(view, "#reading-title-2", "Which evidence would change your mind?")
    assert has_element?(view, "#reading-title-2-context", "Compare both sides.")
    refute has_element?(view, "#reader-reading-tools-2")
    refute has_element?(view, "#reader-node-header-2 #reader-bookmark-node-2")
    refute has_element?(view, "#reader-node-header-2 #reader-node-2-highlights")
    refute has_element?(view, "#outline-reading-node-2-ask")
    refute has_element?(view, "#reader-node-actions-2 #reader-bookmark-node-2")
    render_click(view, "open_follow_up", %{"id" => "2"})
    assert has_element?(view, "#reader-answer-drawer-2:not([hidden])")
    assert has_element?(view, "#selection-input-form-answer-actions-2-ask")
    assert has_element?(view, "#selection-input-form-answer-actions-2-comment")
    refute has_element?(view, "#selection-input-form-answer-actions-2-thinking-tools")
    refute has_element?(view, "#selection-input-form-answer-actions-2-learning-options")

    assert has_element?(
             view,
             "#selection-input-form-answer-actions-2-answer-level",
             "Next AI answer"
           )

    assert_push_event(view, "focus_reader_composer", %{id: "2"})
  end

  test "outline branches can be expanded without changing the selected idea", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}")
    assert has_element?(view, "#outline-row-5[hidden]")
    view |> element("#outline-branch-4") |> render_click()
    refute has_element?(view, "#outline-row-5[hidden]")
    assert has_element?(view, "#outline-node-1[aria-current='location']")
    view |> element("#outline-branch-4") |> render_click()
    assert has_element?(view, "#outline-row-5[hidden]")

    data =
      update_in(sample_graph_data(), ["nodes"], fn nodes ->
        Enum.map(nodes, fn
          %{"id" => "4"} = node -> Map.put(node, "class", "user")
          node -> node
        end)
      end)

    commented_graph = create_graph(data)
    {:ok, comments, _} = live(conn, ~p"/g/#{commented_graph.slug}")
    comments |> element("#outline-comments-2") |> render_click()
    comments |> element("#outline-branch-4") |> render_click()
    refute has_element?(comments, "#outline-row-4[hidden]")
    refute has_element?(comments, "#outline-row-5[hidden]")

    comments |> element("#outline-comments-2") |> render_click()
    assert has_element?(comments, "#outline-row-4[hidden]")
    assert has_element?(comments, "#outline-row-5[hidden]")
    assert has_element?(comments, "#outline-mobile-row-5[hidden]")

    comments |> element("#outline-comments-2") |> render_click()
    refute has_element?(comments, "#outline-row-5[hidden]")
  end

  test "mobile reader actions expose exploration, questions, search, and More", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2&path=4")
    assert has_element?(view, "#reader-mobile-toolbar[aria-label='Reader actions']")

    assert has_element?(
             view,
             "#reader-mobile-toolbar #reader-mobile-ask"
           )

    assert has_element?(view, "#reader-mobile-ask")
    refute has_element?(view, "#reader-workspace-bar-ask-question")

    assert has_element?(view, "#reader-more[aria-controls='right-panel']")

    assert has_element?(
             view,
             "#reader-workspace-bar-graph[href*='node=2'][href*='path=4']"
           )

    refute has_element?(view, "#reader-mobile-menu")
    view |> element("#reader-style-compact") |> render_click()
    assert has_element?(view, "#outline-layout[data-reading-density='compact']")
    assert has_element?(view, "#reader-style-compact[aria-pressed='true']")
    view |> element("#reader-mobile-search") |> render_click()
    assert has_element?(view, "#outline-quick-search-input")
    view |> element("#outline-quick-search-close") |> render_click()
    view |> element("#reader-workspace-bar-share") |> render_click()
    assert has_element?(view, "#share-modal-hook")
  end

  test "unified tools drawer saves reader styles without changing other preferences", %{
    conn: conn
  } do
    graph = create_graph()
    user = user_fixture()
    {:ok, view, _} = conn |> log_in_user(user) |> live(~p"/g/#{graph.slug}")

    assert has_element?(
             view,
             "#reader-more[aria-controls='right-panel']"
           )

    refute has_element?(view, "#reader-style-custom")
    refute has_element?(view, "#reader-appearance-panel")
    assert has_element?(view, "#right-panel #reading-style-options")
    assert has_element?(view, "#right-panel #details-export")
    refute has_element?(view, "#right-panel #reader-grid-tools-presentation")
    view |> element("#reader-style-large_print") |> render_click()

    assert has_element?(
             view,
             "#outline-layout[data-reading-font='sans'][data-reading-density='large']"
           )

    assert has_element?(view, "#reader-style-large_print[aria-pressed='true']")
    updated = Dialectic.Accounts.get_user!(user.id)
    assert updated.reading_font == "sans"
    assert updated.reading_density == "large"
    assert updated.graph_direction == user.graph_direction
    assert has_element?(view, "#reader-appearance-status", "saved")
    view |> element("#next-choice-3") |> render_click()
    assert has_element?(view, "#outline-layout[data-reading-density='large']")
    {:ok, grid_view, _} = conn |> log_in_user(user) |> live(~p"/g/#{graph.slug}/graph")

    assert has_element?(
             grid_view,
             "#graph-layout[data-reading-density='large'][data-reading-font='sans']"
           )

    assert has_element?(grid_view, "#reader-style-large_print[aria-pressed='true']")
    grid_view |> element("#reader-style-book") |> render_click()

    assert has_element?(
             grid_view,
             "#graph-layout[data-reading-density='comfortable'][data-reading-font='serif']"
           )

    assert has_element?(grid_view, "#reader-appearance-status", "saved")
    updated = Dialectic.Accounts.get_user!(user.id)
    assert updated.graph_view_mode == user.graph_view_mode
    {:ok, reader_view, _} = conn |> log_in_user(user) |> live(~p"/g/#{graph.slug}")
    assert has_element?(reader_view, "#outline-layout[data-reading-font='serif']")
    assert has_element?(reader_view, "#reader-style-book[aria-pressed='true']")
  end

  test "guest reader style dropdown applies presets for this visit", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}")
    view |> element("#reader-style-screen") |> render_click()

    assert has_element?(
             view,
             "#outline-layout[data-reading-font='sans'][data-reading-density='comfortable']"
           )

    assert has_element?(view, "#reader-appearance-status", "this visit")
    view |> element("#reader-style-compact") |> render_click()

    assert has_element?(
             view,
             "#outline-layout[data-reading-font='sans'][data-reading-density='compact']"
           )

    assert has_element?(view, "#reader-style-compact[aria-pressed='true']")
    view |> element("#reader-style-book") |> render_click()
    assert has_element?(view, "#outline-layout[data-reading-font='serif']")
  end

  test "retains saved reading preferences when choosing a path", %{conn: conn} do
    graph = create_graph()
    user = user_fixture()

    {:ok, user} =
      Dialectic.Accounts.update_user_appearance(user, %{
        reading_font: "sans",
        reading_density: "large"
      })

    {:ok, view, _html} = conn |> log_in_user(user) |> live(~p"/g/#{graph.slug}")

    assert has_element?(
             view,
             "#outline-layout[data-reading-font='sans'][data-reading-density='large']"
           )

    view |> element("#next-choice-3") |> render_click()
    assert has_element?(view, "#reading-node-3")

    assert has_element?(
             view,
             "#outline-layout[data-reading-font='sans'][data-reading-density='large']"
           )
  end

  test "mounts the reader at the start of the graph and renders through the next split", %{
    conn: conn
  } do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}")
    assigns = :sys.get_state(view.pid).socket.assigns

    assert assigns.graph_id == graph.title
    assert assigns.node.id == "1"
    assert Enum.map(assigns.reading_chain, & &1.id) == ["1", "2"]
    assert assigns.reading_terminal.id == "2"
    assert Enum.map(assigns.next_choices, & &1.id) == ["3", "4"]
    assert is_nil(assigns.compare_context)

    assert has_element?(
             view,
             "#outline-layout[data-reading-density='comfortable'][data-reading-font='serif'][data-graph-view-mode='spaced'][data-graph-direction='TB']"
           )

    refute has_element?(view, "#outline-scroll-shell[phx-hook='ReaderScroll']")
    assert has_element?(view, "#outline-detail[phx-hook='ReaderScroll']")
    assert has_element?(view, "#outline-tree[phx-hook='OutlineNav']")
    assert has_element?(view, "#outline-mobile-nav")
    assert has_element?(view, "#outline-detail")
    assert has_element?(view, "#outline-node-1")
    assert has_element?(view, "#outline-node-1[data-outline-selected='true']")
    assert has_element?(view, "#outline-mobile-node-1")
    assert has_element?(view, "#reader-workspace-bar-graph")

    assert has_element?(
             view,
             "#reader-workspace-bar-graph[data-view-transition-direction='graph']"
           )

    assert has_element?(view, "#reading-node-1")
    assert has_element?(view, "#reading-node-2")
    assert has_element?(view, "#reading-node-1 h2.reader-heading")
    assert has_element?(view, "#reading-node-1", "Starting question")
    refute has_element?(view, "#outline-reading-node-1-ask")
    assert has_element?(view, "#reading-node-2 #reader-contributor-2", "Question")
    assert has_element?(view, "#outline-next-choices")
    assert has_element?(view, "#next-choice-3[data-path-action-card]")
    assert has_element?(view, "#next-choice-4[data-path-action-card]")
    assert has_element?(view, "#next-choice-3 [data-path-title]")
    refute has_element?(view, "#outline-branch-compare")
  end

  test "long starting questions use reading typography and preserve their full prompt in both views",
       %{conn: conn} do
    question =
      "Does control over how and when people work create genuine freedom, and how do we measure that freedom when economic pressures limit the available choices?"

    context = "Compare the risks carried by workers and by the people who depend on them."

    for remainder <- [nil, context] do
      prompt = Enum.join(Enum.reject([question, remainder], &is_nil/1), " ")

      data =
        update_in(sample_graph_data(), ["nodes"], fn nodes ->
          Enum.map(nodes, fn
            %{"id" => "1"} = node -> Map.put(node, "content", "## " <> prompt)
            node -> node
          end)
        end)

      graph = create_graph(data)

      for {path, id} <- [
            {~p"/g/#{graph.slug}?node=1", "reading-title-1"},
            {~p"/g/#{graph.slug}/graph?node=1", "markdown-title-1"}
          ] do
        {:ok, view, _html} = live(conn, path)

        assert has_element?(view, "h2##{id}.reader-question-title", question)

        if remainder do
          assert has_element?(view, "p##{id}-context", remainder)
        else
          refute has_element?(view, "##{id}-context")
        end
      end
    end
  end

  test "multiline starting prompts render the opening as a paragraph with the rest of the prompt",
       %{
         conn: conn
       } do
    opening = "“AI-generated content is more like genius than garbage.”"

    remainder =
      "“AI-generated content is more like garbage than genius.”\n\nSynthesize both views."

    content = "## " <> opening <> "\n\n" <> remainder

    data =
      update_in(sample_graph_data(), ["nodes"], fn nodes ->
        Enum.map(nodes, fn
          %{"id" => "1"} = node -> Map.put(node, "content", content)
          node -> node
        end)
      end)

    graph = create_graph(data)
    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}")

    assert has_element?(view, "#reading-title-1", "Starting question")
    assert has_element?(view, "#reading-prompt-1 p#reading-prompt-opening-1", opening)
    refute has_element?(view, "#reading-node-1 h2", opening)

    assert has_element?(
             view,
             "#reading-prompt-1 #outline-markdown-body-1[data-body-only='true']"
           )

    for paragraph <- String.split(remainder, "\n\n") do
      assert has_element?(
               view,
               "#outline-markdown-body-1 [data-role='server-markdown-fallback']",
               paragraph
             )
    end

    assert has_element?(view, "#reading-highlight-1[phx-hook='TextSelectionHook']")
  end

  test "node_id param selects the requested node and keeps its outline entry", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=3")
    assigns = :sys.get_state(view.pid).socket.assigns

    assert assigns.selected_node_id == "3"
    assert assigns.node.id == "3"
    assert Enum.map(assigns.selected_path, & &1.id) == ["1", "2", "3"]
    assert Enum.map(assigns.reading_chain, & &1.id) == ["1", "2", "3"]
    assert assigns.compare_context.root.id == "2"
    assert Enum.find(assigns.compare_branches, &(&1.id == "3")).active?
    assert has_element?(view, "#outline-node-3")

    refute has_element?(view, "#outline-response-level-3")
    refute has_element?(view, "#outline-mobile-response-level-3")

    assert has_element?(view, "#reading-node-1")
    assert has_element?(view, "#reading-node-2")
    assert has_element?(view, "#reading-node-3[data-reading-selected='true']")
    refute render(view) =~ "Selected point"

    assert has_element?(
             view,
             "#reader-response-level-3[data-response-level='expert']",
             "In-depth level"
           )

    assert has_element?(view, "#outline-end-state")
    assert has_element?(view, "#branch-compare-card-4")
    assert has_element?(view, "#branch-compare-card-4", "Read this path")
    refute has_element?(view, "#branch-compare-card-4", "Read instead")
    refute has_element?(view, "#branch-compare-card-3")
    refute has_element?(view, "#outline-next-choices")
  end

  test "branch root renders a single choice section", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2")
    assigns = :sys.get_state(view.pid).socket.assigns

    assert assigns.selected_node_id == "2"
    assert Enum.map(assigns.reading_chain, & &1.id) == ["1", "2"]
    assert assigns.compare_context.root.id == "2"
    assert Enum.map(assigns.next_choices, & &1.id) == ["3", "4"]
    assert has_element?(view, "#outline-next-choices")
    assert has_element?(view, "#next-choice-3[data-path-action-card]")
    assert has_element?(view, "#next-choice-4[data-path-action-card]")
    assert has_element?(view, "#next-choice-3 [data-path-action]", "Read this path")
    refute has_element?(view, "#outline-branch-compare")
    refute has_element?(view, "#outline-end-state")

    view |> element("#outline-choose-path") |> render_click()

    refute has_element?(view, "#outline-next-choices")
    refute has_element?(view, "#outline-end-state")
    refute has_element?(view, "#outline-branch-compare")
    assert has_element?(view, "#outline-show-all-paths")
  end

  test "reader expands a single-child path until the leaf", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=4")
    assigns = :sys.get_state(view.pid).socket.assigns

    assert assigns.selected_node_id == "4"
    assert Enum.map(assigns.reading_chain, & &1.id) == ["1", "2", "4", "5"]
    assert assigns.reading_terminal.id == "5"
    assert assigns.next_choices == []
    assert assigns.compare_context.root.id == "2"
    assert has_element?(view, "#reading-node-1")
    assert has_element?(view, "#reading-node-2")
    assert has_element?(view, "#reading-node-4[data-reading-selected='true']")
    assert has_element?(view, "#reading-node-5")
    assert has_element?(view, "#outline-end-state")
    refute has_element?(view, "#outline-end-follow-up")
    assert has_element?(view, "#reader-contribution-sign-in")

    refute has_element?(
             view,
             ~s(#outline-end-follow-up[phx-value-id="5"])
           )

    assert has_element?(view, "#outline-branch-compare")
    assert has_element?(view, "#branch-compare-card-3[data-path-action-card]")
    assert has_element?(view, "#branch-compare-card-3[data-phx-link='patch']")
    assert has_element?(view, "#branch-compare-card-3 [data-path-action]", "Read this path")
    refute has_element?(view, "#outline-next-choices")

    view |> element("#outline-choose-path") |> render_click()

    assert has_element?(view, "#reading-node-1")
    assert has_element?(view, "#reading-node-2")
    assert has_element?(view, "#reading-node-4[data-reading-selected='true']")
    refute has_element?(view, "#reading-node-5")
    refute has_element?(view, "#outline-node-3")
    refute has_element?(view, "#outline-node-5")
  end

  test "scrolling the document updates the active outline node without rebuilding it", %{
    conn: conn
  } do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=4")

    original_chain =
      view.pid
      |> :sys.get_state()
      |> then(& &1.socket.assigns.reading_chain)
      |> Enum.map(& &1.id)

    render_hook(view, "reader_node_viewed", %{"id" => "2"})

    assigns = :sys.get_state(view.pid).socket.assigns
    assert assigns.selected_node_id == "2"
    assert Enum.map(assigns.selected_path, & &1.id) == ["1", "2"]
    assert Enum.map(assigns.reading_chain, & &1.id) == original_chain
    assert has_element?(view, "#outline-node-2[data-outline-selected='true']")
    assert has_element?(view, "#reading-node-2[data-reading-selected='true']")
    assert has_element?(view, "#reading-node-4")
  end

  test "chooses one reader path and restores all outline paths", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=3")

    assert has_element?(
             view,
             "#outline-row-3 #outline-choose-path",
             "Show path to here"
           )

    assert has_element?(
             view,
             "#outline-mobile-row-3 #outline-mobile-choose-path",
             "Show path to here"
           )

    assert has_element?(view, "#outline-node-4")
    assert has_element?(view, "#outline-node-5")

    view |> element("#outline-choose-path") |> render_click()

    assert_patch(view, ~p"/g/#{graph.slug}?node=3&path=3")
    assert has_element?(view, "#outline-node-1")
    assert has_element?(view, "#outline-node-2")
    assert has_element?(view, "#outline-node-3[data-outline-selected='true']")
    assert has_element?(view, "#outline-row-1[style='margin-left: 0.0rem;']")
    assert has_element?(view, "#outline-row-2[style='margin-left: 0.0rem;']")
    assert has_element?(view, "#outline-row-3[style='margin-left: 0.0rem;']")
    refute has_element?(view, "#outline-node-2", "Split")
    refute has_element?(view, "#outline-node-3", "Here")
    refute has_element?(view, "#outline-node-4")
    refute has_element?(view, "#outline-node-5")
    refute has_element?(view, "#outline-mobile-node-4")
    assert has_element?(view, "#outline-show-all-paths", "Show full conversation")
    assert has_element?(view, "#outline-mobile-show-all-paths", "Clear filter")

    view |> element("#outline-node-2") |> render_click()

    assert_patch(view, ~p"/g/#{graph.slug}?node=2&path=3")
    assert has_element?(view, "#outline-node-2[data-outline-selected='true']")
    assert has_element?(view, "#outline-node-3")
    refute has_element?(view, "#outline-node-4")
    refute has_element?(view, "#outline-node-5")
    assert has_element?(view, "#outline-show-all-paths")

    view |> element("#outline-show-all-paths") |> render_click()

    assert_patch(view, ~p"/g/#{graph.slug}?node=2")
    assert has_element?(view, "#outline-node-4")
    assert has_element?(view, "#outline-node-5")
    assert has_element?(view, "#outline-node-2[data-outline-selected='true']")
    refute has_element?(view, "#outline-show-all-paths")
  end

  test "hides redundant path filtering for a linear conversation", %{conn: conn} do
    graph = create_graph(long_title_graph_data())

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2")

    refute has_element?(view, "#outline-row-2 #outline-choose-path")
    refute has_element?(view, "#outline-mobile-row-2 #outline-mobile-choose-path")
  end

  test "restores a shared reader path from the URL", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2&path=4")
    assigns = :sys.get_state(view.pid).socket.assigns

    assert assigns.paths_filtered?
    assert assigns.path_focus_ids == ["1", "2", "4"]
    assert Enum.map(assigns.visible_outline_nodes, & &1.id) == ["1", "2", "4"]
    assert Enum.map(assigns.visible_reading_chain, & &1.id) == ["1", "2", "4"]
    assert assigns.selected_node_id == "2"
    assert has_element?(view, "#outline-node-2[data-outline-selected='true']")
    assert has_element?(view, ~s(#outline-node-4[href="/g/#{graph.slug}?node=4&path=4"]))

    assert has_element?(
             view,
             ~s(#reader-workspace-bar-graph[href="/g/#{graph.slug}/graph?node=2&path=4"])
           )

    assert has_element?(view, "#outline-show-all-paths")
  end

  test "compare branches keep their own lead nodes when branches reconverge", %{conn: conn} do
    graph = create_graph(shared_leaf_graph_data())

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=5")
    assigns = :sys.get_state(view.pid).socket.assigns

    branch_leads =
      assigns.compare_branches
      |> Map.new(fn branch -> {branch.id, branch.lead.id} end)

    assert assigns.compare_context.root.id == "2"
    assert branch_leads["3"] == "3"
    assert branch_leads["4"] == "4"
  end

  test "patching from the outline jumps to the selected document section", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2")

    view
    |> element("#next-choice-3")
    |> render_click()

    assert_patch(view, ~p"/g/#{graph.slug}?node=3")
    assert_push_event(view, "scroll_to_reader_node", %{id: "3"})

    assigns = :sys.get_state(view.pid).socket.assigns
    assert Enum.map(assigns.reading_chain, & &1.id) == ["1", "2", "3"]
    assert has_element?(view, "#reading-node-3[data-reading-selected='true']")
  end

  test "deep outlines stay flat and navigable without nesting controls", %{conn: conn} do
    graph = create_graph(deeply_nested_graph_data())

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}")
    assert has_element?(view, "#outline-node-4")
    assert has_element?(view, "#outline-node-5")
    assert has_element?(view, "#outline-node-6")
    assert has_element?(view, "#outline-node-7")
    refute has_element?(view, "#outline-toggle-4")
    refute has_element?(view, "#outline-expand-all")
    refute has_element?(view, "#outline-reset-folds")
  end

  test "selected article title shows the full node text in the reader and outline", %{conn: conn} do
    graph = create_graph(long_title_graph_data())

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2")
    assigns = :sys.get_state(view.pid).socket.assigns

    full_title =
      "Please explain in detail how modern genetics and epigenetic memory might provide a physical mechanism for the transmission of Jungian archetypes across generations?"

    assert assigns.node.full_title == full_title
    assert assigns.node.title != full_title
    assert has_element?(view, "#outline-detail h2", full_title)
    assert has_element?(view, "#outline-node-2", full_title)
    refute render(view) =~ "You are here:"
  end

  test "share button opens the share modal with a reader url for the current node", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2")

    assert has_element?(view, "#reader-workspace-bar-share")

    view
    |> element("#reader-workspace-bar-share")
    |> render_click()

    share_url = "#{DialecticWeb.Endpoint.url()}/g/#{graph.slug}?node=2"

    assert has_element?(view, "#share-modal-hook")
    assert has_element?(view, ~s(#share-url-input[value="#{share_url}"]))
    refute render(view) =~ "Generating preview..."

    assert has_element?(view, "#share-copy-btn", "Copy link")
    assert has_element?(view, "#share-feedback[role='status']")
    assert has_element?(view, "#share-social-whatsapp")
    assert has_element?(view, "#share-social-email[href^='mailto:']")
    refute has_element?(view, "#share-image-options")
    refute has_element?(view, "#share-download-image")
    refute has_element?(view, "[aria-label='Copy embed code']")

    view |> element("#share-view-grid") |> render_click()
    grid_url = "#{DialecticWeb.Endpoint.url()}/g/#{graph.slug}/graph?node=2"
    assert has_element?(view, ~s(#share-url-input[value="#{grid_url}"]))
    assert has_element?(view, "#share-view-grid[aria-pressed='true']")

    view |> element("#share-view-reader") |> render_click()
    assert has_element?(view, ~s(#share-url-input[value="#{share_url}"]))

    view |> element("#share-node-toggle") |> render_click()
    whole_url = "#{DialecticWeb.Endpoint.url()}/g/#{graph.slug}"
    assert has_element?(view, ~s(#share-url-input[value="#{whole_url}"]))
  end

  test "share button includes the chosen path and viewed chapter", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=3&path=3")
    render_hook(view, "reader_node_viewed", %{"id" => "2"})

    view
    |> element("#reader-workspace-bar-share")
    |> render_click()

    share_url = "#{DialecticWeb.Endpoint.url()}/g/#{graph.slug}?node=2&path=3"

    assert has_element?(view, ~s(#share-url-input[value="#{share_url}"]))
  end

  test "highlight share button opens the share modal for the selected quote", %{conn: conn} do
    graph = create_graph(highlight_graph_data())
    user = user_fixture()
    conn = log_in_user(conn, user)

    {:ok, highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "5",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 12,
        selected_text_snapshot: "Meaning is use.",
        created_by_user_id: user.id
      })

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=5")

    view
    |> element("#highlight-share-#{highlight.id}")
    |> render_click()

    share_url = "#{DialecticWeb.Endpoint.url()}/g/#{graph.slug}?node=5&highlight=#{highlight.id}"

    assert has_element?(view, "#share-modal-hook")
    assert has_element?(view, "#share-modal-title-outline-share-modal", "Share quote")
    assert has_element?(view, ~s(#share-url-input[value="#{share_url}"]))

    assert has_element?(view, "#share-social-whatsapp")
    refute has_element?(view, "#share-download-image")
  end

  test "reader exposes skip links and identifies the current outline item", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    assert has_element?(view, "#main-content[tabindex='-1']")
    assert has_element?(view, "#reader-skip-to-response[href='#reading-node-2']")
    assert has_element?(view, "#outline-node-2[aria-current='location']")
    assert has_element?(view, "#outline-mobile-node-2[aria-current='location']")
    refute has_element?(view, "#outline-node-1[aria-current]")
    view |> element("#outline-node-3") |> render_click()
    assert has_element?(view, "#reader-skip-to-response[href='#reading-node-3']")
    assert has_element?(view, "#outline-node-3[aria-current='location']")
    refute has_element?(view, "#outline-node-2[aria-current]")
  end

  test "search matches persist on the chosen response and can be cleared", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    view |> element("#reader-mobile-search") |> render_click()

    view
    |> form("#outline-quick-search-form", %{"search_term" => "biologically"})
    |> render_change()

    view |> element("#outline-search-result-4") |> render_click()
    assert has_element?(view, "#outline-reading-flow[data-search-node-id='4']")
    assert has_element?(view, "#reading-node-4 #reader-search-match-notice", "biologically")
    view |> element("#reader-clear-search-matches") |> render_click()
    refute has_element?(view, "#reader-search-match-notice")
    refute has_element?(view, "#outline-reading-flow[data-search-node-id]")
  end

  test "search matches clear when navigating to another response", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    view |> element("#reader-mobile-search") |> render_click()

    view
    |> form("#outline-quick-search-form", %{"search_term" => "biologically"})
    |> render_change()

    view |> element("#outline-search-result-4") |> render_click()
    assert has_element?(view, "#reader-search-match-notice")
    view |> element("#outline-node-2") |> render_click()
    refute has_element?(view, "#reader-search-match-notice")
  end

  test "search exposes every match through show more and resets on a new query", %{conn: conn} do
    template = sample_graph_data()["nodes"] |> hd()

    nodes =
      for id <- 1..12,
          do: Map.merge(template, %{"id" => to_string(id), "content" => "# Needle topic #{id}"})

    edges =
      for id <- 2..12,
          do: %{"data" => %{"id" => "1_#{id}", "source" => "1", "target" => to_string(id)}}

    graph = create_graph(%{"nodes" => nodes, "edges" => edges})
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=1")
    view |> element("#reader-mobile-search") |> render_click()
    view |> form("#outline-quick-search-form", %{"search_term" => "needle"}) |> render_change()
    assert has_element?(view, "#outline-search-status", "12 topics found")
    assert has_element?(view, "#outline-search-status", "Showing 10")
    refute has_element?(view, "#outline-search-result-12")
    view |> element("#outline-search-more") |> render_click()
    assert has_element?(view, "#outline-search-result-12")
    refute has_element?(view, "#outline-search-more")
    view |> form("#outline-quick-search-form", %{"search_term" => "unmatched"}) |> render_change()
    assert has_element?(view, "#outline-search-status", "0 topics found")
    refute has_element?(view, "#outline-search-result-12")
  end

  test "search finds reordered words outside the selected path", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=3&path=3")
    view |> element("#reader-mobile-search") |> render_click()

    view
    |> form("#outline-quick-search-form", %{"search_term" => "biologically archetypes"})
    |> render_change()

    view |> element("#outline-search-result-4") |> render_click()
    assert has_element?(view, "#reading-node-4[data-reading-selected='true']")
    refute has_element?(view, "#outline-quick-search-panel")
  end

  test "search announces result counts and no matches", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}")
    view |> element("#reader-workspace-bar-search") |> render_click()
    assert has_element?(view, "#outline-search-status[role='status'][aria-atomic='true']")
    assert has_element?(view, "label[for='outline-quick-search-input']")

    view
    |> form("#outline-quick-search-form", %{"search_term" => "biologically"})
    |> render_change()

    assert has_element?(view, "#outline-search-status", "1 topic found")

    view
    |> form("#outline-quick-search-form", %{"search_term" => "zzznomatch"})
    |> render_change()

    assert has_element?(view, "#outline-search-status", "0 topics found")
    view |> element("#outline-quick-search-close") |> render_click()
    refute has_element?(view, "#outline-quick-search-panel")
  end

  test "reader search opens from the top bar and patches to the selected result", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2")

    assert has_element?(view, "#reader-workspace-bar-search")

    view
    |> element("#reader-workspace-bar-search")
    |> render_click()

    assert has_element?(view, "#outline-quick-search-panel")

    view
    |> element("#outline-quick-search-form")
    |> render_change(%{"search_term" => "biologically"})

    assert has_element?(
             view,
             "#outline-search-result-4",
             "Could archetypes be explained biologically?"
           )

    view
    |> element("#outline-search-result-4")
    |> render_click()

    assert_patch(view, ~p"/g/#{graph.slug}?node=4")
  end

  test "grid update notifications stay consistent between reader and grid views", %{conn: conn} do
    user = user_fixture()
    graph = create_graph()

    {:ok, view, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/g/#{graph.slug}?node=2")

    assert has_element?(view, "#reader-tools-follow[aria-pressed='false']")

    view
    |> element("#reader-tools-follow")
    |> render_click()

    assert Follows.following_graph?(user, graph)
    assert has_element?(view, "#reader-tools-follow[aria-pressed='true']")

    {:ok, grid_view, _html} =
      view
      |> element("#reader-workspace-bar-graph")
      |> render_click()
      |> follow_redirect(log_in_user(conn, user))

    assert has_element?(
             grid_view,
             "#reader-tools-follow[aria-pressed='true'] .hero-bell"
           )

    grid_view
    |> element("#reader-tools-follow")
    |> render_click()

    refute Follows.following_graph?(user, graph)

    {:ok, reader_view, _html} =
      grid_view
      |> element("#graph-workspace-bar-reader")
      |> render_click()
      |> follow_redirect(log_in_user(conn, user))

    assert has_element?(
             reader_view,
             "#reader-tools-follow[aria-pressed='false'] .hero-bell"
           )
  end

  test "reader can bookmark and remove a bookmark from a node", %{conn: conn} do
    user = user_fixture()
    graph = create_graph()

    {:ok, view, _html} =
      conn
      |> log_in_user(user)
      |> live(~p"/g/#{graph.slug}?node=3")

    assert has_element?(view, "#reader-bookmark-node-3[aria-pressed='false']")
    assert has_element?(view, "#reader-bookmark-node-3 .hero-bookmark")

    view
    |> element("#reader-bookmark-node-3")
    |> render_click()

    assert Notes.list_noted_node_ids(graph.title, user) == ["3"]
    assert has_element?(view, "#reader-bookmark-node-3[aria-pressed='true']")
    assert has_element?(view, "#reader-bookmark-node-3 .hero-bookmark-solid")

    view
    |> element("#reader-bookmark-node-3")
    |> render_click()

    assert Notes.list_noted_node_ids(graph.title, user) == []
    assert has_element?(view, "#reader-bookmark-node-3[aria-pressed='false']")
  end

  test "reader bookmark prompts logged-out readers to sign in", %{conn: conn} do
    graph = create_graph()
    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=3")

    view
    |> element("#reader-bookmark-node-3")
    |> render_click()

    assert has_element?(view, "#reader-login-modal")
    assert render(view) =~ "Login Required"
  end

  test "crafted unauthenticated reader unfollow event opens the login modal", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2")

    html = render_click(view, "unfollow_graph")

    assert html =~ "Login Required"
  end

  test "reader search matches source text and renders a preview snippet", %{conn: conn} do
    graph = create_graph(source_text_graph_data())

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=2")

    view
    |> element("#reader-workspace-bar-search")
    |> render_click()

    view
    |> element("#outline-quick-search-form")
    |> render_change(%{"search_term" => "synaptic"})

    assert has_element?(view, "#outline-search-result-4", "Could biology still matter?")
    assert has_element?(view, "#outline-search-result-4", "Source")

    assert has_element?(
             view,
             "#outline-search-result-4",
             "synaptic tagging and epigenetic priming"
           )
  end

  test "reader renders a highlights drawer toggle with the current count", %{conn: conn} do
    graph = create_graph(highlight_graph_data())
    user = user_fixture()
    conn = log_in_user(conn, user)

    {:ok, _highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "5",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 5,
        selected_text_snapshot: "Maybe",
        created_by_user_id: user.id
      })

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=4")

    assert has_element?(view, "#more-saved-highlights")
    assert has_element?(view, "#more-saved-highlights", "1")
    assert has_element?(view, "#highlights-drawer", "1 saved passage and connected ideas")
    assert has_element?(view, "#reader-highlights-close")
  end

  test "reader toggles highlights for a non-root node", %{conn: conn} do
    graph = create_graph(highlight_graph_data())
    user = user_fixture()
    conn = log_in_user(conn, user)

    full_quote =
      "A complete highlighted passage should remain visible in the node-level list even when it is longer than the previous one-hundred-and-twenty-character preview limit."

    {:ok, _highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "5",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 5,
        selected_text_snapshot: full_quote,
        created_by_user_id: user.id
      })

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=4")
    toggle = "#reader-node-5-highlights"
    list = "#reader-node-5-highlight-list"

    assert has_element?(view, "#{toggle}[aria-expanded='false']")
    refute has_element?(view, list)

    view
    |> element(toggle)
    |> render_click()

    assert has_element?(view, "#{toggle}[aria-expanded='true']")
    assert has_element?(view, list, full_quote)

    view
    |> element(toggle)
    |> render_click()

    assert has_element?(view, "#{toggle}[aria-expanded='false']")
    refute has_element?(view, list)
  end

  test "reader filters highlights to the selected path", %{conn: conn} do
    graph = create_graph(highlight_graph_data())
    user = user_fixture()
    conn = log_in_user(conn, user)

    {:ok, visible_highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "5",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 5,
        selected_text_snapshot: "Maybe",
        created_by_user_id: user.id
      })

    {:ok, hidden_highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "3",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 5,
        selected_text_snapshot: "It describes",
        created_by_user_id: user.id
      })

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=4&path=5")

    assert has_element?(view, "#more-saved-highlights", "1")
    assert has_element?(view, "#highlights-drawer", "1 saved passage and connected ideas")
    assert has_element?(view, "#highlight-card-#{visible_highlight.id}")
    refute has_element?(view, "#highlight-card-#{hidden_highlight.id}")

    view
    |> element("#outline-show-all-paths")
    |> render_click()

    assert_patch(view, ~p"/g/#{graph.slug}?node=4")
    assert has_element?(view, "#more-saved-highlights", "2")
    assert has_element?(view, "#highlight-card-#{visible_highlight.id}")
    assert has_element?(view, "#highlight-card-#{hidden_highlight.id}")
  end

  test "reader loads highlight data for rendered nodes", %{conn: conn} do
    graph = create_graph(highlight_graph_data())
    user = user_fixture()
    conn = log_in_user(conn, user)

    {:ok, highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "5",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 5,
        selected_text_snapshot: "Maybe",
        created_by_user_id: user.id
      })

    {:ok, _link} = Highlights.add_link(highlight, "3", "explain")

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=4")
    assigns = :sys.get_state(view.pid).socket.assigns

    assert length(assigns.highlights) == 1

    assert has_element?(
             view,
             "#reading-highlight-5[phx-hook='TextSelectionHook'][data-highlights-only='false']"
           )

    assert has_element?(
             view,
             "#reading-highlight-5 article.reader-prose.prose #outline-markdown-body-5"
           )

    assert has_element?(view, "#reader-selection-actions-hook[phx-hook='SelectionActions']")

    assert has_element?(
             view,
             "#selection-input-form-selection-actions-primary-actions button[data-selection-action='highlight_only']"
           )

    assert has_element?(
             view,
             "#selection-actions-copy-selection-actions[data-selection-copy]",
             "Copy text"
           )

    assert has_element?(
             view,
             "#selection-input-form-selection-actions-primary-actions button[data-selection-action='explain']"
           )

    assert has_element?(view, "#selection-input-form-selection-actions-ask")
    assert has_element?(view, "#selection-input-form-selection-actions-comment")

    assert_push_event(view, "highlights_loaded", %{
      highlights: [%{node_id: "5", links: [%{node_id: "3", link_type: "explain"}]}]
    })
  end

  test "reader selection action creates a highlight only", %{conn: conn} do
    user = user_fixture()
    conn = log_in_user(conn, user)
    graph = create_graph(highlight_graph_data())

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=5")

    send(view.pid, {
      :selection_action,
      %{
        action: :highlight_only,
        selected_text: "Maybe",
        node_id: "5",
        offsets: %{"start" => 0, "end" => 5},
        highlight: nil
      }
    })

    render(view)

    assert [highlight] = Highlights.list_highlights_with_links(mudg_id: graph.title)
    assert highlight.node_id == "5"
    assert highlight.selection_start == 0
    assert highlight.selection_end == 5
    assert highlight.selected_text_snapshot == "Maybe"
    assert highlight.created_by_user_id == user.id

    assert_push_event(view, "highlights_loaded", %{
      highlights: [%{id: id, node_id: "5"}]
    })

    assert id == highlight.id
  end

  test "reader selection action prompts login for signed-out users", %{conn: conn} do
    graph = create_graph(highlight_graph_data())

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=5")

    send(view.pid, {
      :selection_action,
      %{
        action: :highlight_only,
        selected_text: "Maybe",
        node_id: "5",
        offsets: %{"start" => 0, "end" => 5},
        highlight: nil
      }
    })

    html = render(view)

    assert html =~ "Login Required"
    assert Highlights.list_highlights_with_links(mudg_id: graph.title) == []
  end

  test "highlight link navigation patches the reader to the target node", %{conn: conn} do
    graph = create_graph()

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=4")

    render_hook(view, "navigate_to_node", %{"node_id" => "5"})

    assert_patch(view, ~p"/g/#{graph.slug}?node=5")
  end

  test "clicking a highlight on another node patches the reader with a highlight target", %{
    conn: conn
  } do
    graph = create_graph(highlight_graph_data())
    user = user_fixture()

    {:ok, highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "3",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 5,
        selected_text_snapshot: "It describes",
        created_by_user_id: user.id
      })

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=4")

    highlight_id = "#{highlight.id}"

    render_click(view, "highlight_clicked", %{"id" => highlight_id, "node-id" => "3"})

    assert_patch(view, ~p"/g/#{graph.slug}?node=3&highlight=#{highlight.id}")
    assert_push_event(view, "scroll_to_highlight", %{id: ^highlight_id})
    refute_push_event(view, "scroll_to_reader_node", %{})
  end

  test "clicking a highlight on an outline path node patches when its text is not mounted", %{
    conn: conn
  } do
    graph = create_graph(highlight_graph_data())
    user = user_fixture()

    {:ok, highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "2",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 5,
        selected_text_snapshot: "Could",
        created_by_user_id: user.id
      })

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=5")

    render_click(view, "highlight_clicked", %{"id" => "#{highlight.id}", "node-id" => "2"})

    assert_patch(view, ~p"/g/#{graph.slug}?node=2&highlight=#{highlight.id}")
  end

  test "clicking a highlight already on screen scrolls to it without patching", %{conn: conn} do
    graph = create_graph(highlight_graph_data())
    user = user_fixture()

    {:ok, highlight} =
      Highlights.create_highlight(%{
        mudg_id: graph.title,
        node_id: "5",
        text_source_type: "node",
        selection_start: 0,
        selection_end: 5,
        selected_text_snapshot: "Maybe",
        created_by_user_id: user.id
      })

    {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}?node=5")
    highlight_id = "#{highlight.id}"
    toggle = "#reader-node-5-highlights"
    list = "#reader-node-5-highlight-list"

    view |> element(toggle) |> render_click()

    render_click(view, "highlight_clicked", %{
      "id" => highlight_id,
      "node-id" => "5",
      "source" => "node_list"
    })

    assert_push_event(view, "scroll_to_highlight", %{id: ^highlight_id})
    assert has_element?(view, list)

    render_click(view, "highlight_clicked", %{"id" => highlight_id, "node-id" => "5"})

    refute has_element?(view, list)
  end
end
