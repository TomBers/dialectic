defmodule DialecticWeb.ReaderAnswerActionsTest do
  use DialecticWeb.ConnCase, async: false
  use Oban.Testing, repo: Dialectic.Repo

  import Dialectic.AccountsFixtures
  import Dialectic.GraphFixtures
  import Phoenix.LiveViewTest

  alias Dialectic.Graph.GraphActions

  setup %{conn: conn} do
    nodes =
      for {id, class, content} <- [
            {"1", "origin", "Can we learn better?"},
            {"2", "answer", "## Practice\nExplain it in your own words."},
            {"3", "answer", "## Recall\nTry again tomorrow."}
          ] do
        %{
          "id" => id,
          "class" => class,
          "content" => content,
          "user" => "anonymous",
          "deleted" => false,
          "compound" => false,
          "noted_by" => []
        }
      end

    graph =
      insert_graph(%{
        title: "Reader answer #{System.unique_integer([:positive])}",
        data: %{
          "nodes" => nodes,
          "edges" => [
            %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}},
            %{"data" => %{"id" => "2_3", "source" => "2", "target" => "3"}}
          ]
        }
      })

    user = user_fixture()
    %{graph: graph, user: user, guest_conn: conn, conn: log_in_user(conn, user)}
  end

  test "readers can resume across views without overriding a direct link", %{
    conn: conn,
    guest_conn: guest,
    graph: graph
  } do
    {:ok, _, _} = live(conn, ~p"/g/#{graph.slug}/graph?node=3")
    {:ok, reader, _} = live(conn, ~p"/g/#{graph.slug}?node=1")
    assert has_element?(reader, "#reader-resume-link[href*='node=3']", "Recall")
    reader |> element("#reader-resume-link") |> render_click()
    refute has_element?(reader, "#reader-resume-link")
    {:ok, linked, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    refute has_element?(linked, "#reader-resume-link")
    {:ok, other, _} = live(log_in_user(guest, user_fixture()), ~p"/g/#{graph.slug}?node=1")
    refute has_element?(other, "#reader-resume-link")
  end

  test "grid overview jumps to an answer and reflects the current position", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}/graph?node=2")
    view |> element("#grid-overview-toggle") |> render_click()
    assert has_element?(view, "#grid-overview-node-2[aria-current=location]", "Practice")
    assert has_element?(view, "#grid-overview-node-2 .hero-sparkles")
    view |> element("#grid-overview-node-3") |> render_click()
    refute has_element?(view, "#grid-overview")
    assert_push_event(view, "center_node", %{id: "3"})
    assert has_element?(view, "#cy[data-node='3']")
  end

  test "the Grid follows existing answers and remembers visited ideas", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}/graph?node=1")

    assert has_element?(
             view,
             "#grid-card-icons [data-card-type='question'] .hero-question-mark-circle"
           )

    assert has_element?(
             view,
             "#grid-card-icons [data-card-type='assumptions'] .hero-cube-transparent"
           )

    assert has_element?(view, "#grid-child-3 .hero-sparkles")
    assert has_element?(view, "#grid-previous[disabled]")
    assert has_element?(view, "#grid-origin-outline", "3 contributions")
    assert has_element?(view, "#grid-child-3")
    view |> element("#origin-first-response") |> render_click()
    assert has_element?(view, "#grid-parent-1")
    assert has_element?(view, "#grid-action-guide")
    view |> element("#grid-child-3") |> render_click()
    assert has_element?(view, "#cy[data-node='3']")
    view |> element("#grid-previous") |> render_click()
    assert has_element?(view, "#cy[data-node='2']")
    view |> element("#grid-next") |> render_click()
    assert has_element?(view, "#cy[data-node='3']")
    view |> element("#grid-home") |> render_click()
    assert has_element?(view, "#cy[data-node='1']")
    view |> element("#grid-overview-toggle") |> render_click()
    assert has_element?(view, "[data-outline-row='3'][data-recent='1']")
  end

  test "paths look back and branches include follow-ups in both views", %{
    conn: conn,
    graph: graph
  } do
    {:ok, grid, _} = live(conn, ~p"/g/#{graph.slug}/graph?node=2")
    grid |> element("#grid-focus-path") |> render_click()
    assert has_element?(grid, ~s|#cy[data-reader-path-ids='["1","2"]']|)
    grid |> element("#grid-focus-branch") |> render_click()

    assert has_element?(
             grid,
             ~s|#cy[data-reader-branch-root='2'][data-reader-path-ids='["2","3"]']|
           )

    assert has_element?(grid, "#graph-workspace-bar-reader[href*='branch=2']")
    grid |> element("#grid-child-3") |> render_click()
    assert has_element?(grid, "#cy[data-node='3'][data-reader-branch-root='2']")
    grid |> element("#grid-show-all") |> render_click()
    refute has_element?(grid, "#grid-focus-status")
    {:ok, reader, _} = live(conn, ~p"/g/#{graph.slug}?node=3&branch=2")
    refute has_element?(reader, "#reading-node-1")
    assert has_element?(reader, "#reading-node-2")
    assert has_element?(reader, "#reading-node-3")
  end

  test "sharing retains the focused branch across view choices until scope changes", %{
    conn: conn,
    graph: graph
  } do
    {:ok, grid, _} = live(conn, ~p"/g/#{graph.slug}/graph?node=3&branch=2")
    grid |> element("#grid-action-share") |> render_click()
    assert has_element?(grid, "#share-scope-branch[aria-pressed=true]")
    assert has_element?(grid, "#share-url-input[value*='branch=2'][value*='node=3']")
    grid |> element("#share-view-reader") |> render_click()
    assert has_element?(grid, "#share-url-input[value*='branch=2'][value*='node=3']")
    grid |> element("#share-scope-path") |> render_click()
    assert has_element?(grid, "#share-url-input[value*='path=3']")
    grid |> element("#share-scope-all") |> render_click()
    refute has_element?(grid, "#share-url-input[value*='path=']")
    refute has_element?(grid, "#share-url-input[value*='branch=']")
  end

  test "a passage follow-up links back to the original answer in both views", %{
    conn: conn,
    graph: graph
  } do
    [root, original, last] = graph.data["nodes"]
    passage = "Explain it in your own words."
    question = %{last | "class" => "question", "content" => "How does that help?"}
    reply = Map.merge(last, %{"id" => "4", "source_text" => passage})
    edge = %{"data" => %{"id" => "3_4", "source" => "3", "target" => "4"}}

    data = %{
      "nodes" => [root, original, question, reply],
      "edges" => graph.data["edges"] ++ [edge]
    }

    graph |> Ecto.Changeset.change(data: data) |> Dialectic.Repo.update!()

    {:ok, reader, _} = live(conn, ~p"/g/#{graph.slug}?node=4")
    assert has_element?(reader, "#reader-source-passage-4 blockquote", passage)
    reader |> element("#reader-return-to-source-4") |> render_click()
    assert_patch(reader, ~p"/g/#{graph.slug}?node=2")

    {:ok, grid, _} = live(conn, ~p"/g/#{graph.slug}/graph?node=4")
    assert has_element?(grid, "#grid-return-to-source-4[phx-value-node_id='2']")
  end

  test "a private copy preserves the selected idea and excludes personal state", %{
    conn: conn,
    graph: graph,
    user: user,
    guest_conn: guest
  } do
    alias Dialectic.DbActions.Graphs
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=3")
    view |> element("#reader-private-copy") |> render_click()
    copy = Graphs.get_graph_by_title("Copy of " <> graph.title)
    assert copy.user_id == user.id
    refute copy.is_public
    assert copy.data["edges"] == graph.data["edges"]
    assert Enum.all?(copy.data["nodes"], &(&1["user"] == "" and &1["noted_by"] == []))
    assert_redirect(view, ~p"/g/#{copy.slug}?node=3")
    {:ok, copied, _} = live(conn, ~p"/g/#{copy.slug}?node=3")
    assert has_element?(copied, "#reader-ask-3")
    refute has_element?(copied, "#reader-private-copy")
    {:ok, anonymous, _} = live(guest, ~p"/g/#{graph.slug}?node=3")
    refute has_element?(anonymous, "#reader-private-copy")
    assert {:error, :unavailable} = Graphs.private_copy(copy.title, user_fixture())
  end

  test "Ask uses the visible answer and follows explicit targets across views", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=1")
    assert has_element?(view, "#outline-row-1[data-turn='1']")
    assert has_element?(view, "#outline-row-2[data-turn='1']")
    assert has_element?(view, "#outline-row-3[data-turn='3']")
    refute has_element?(view, "#outline-choose-path")
    assert has_element?(view, "#reader-passage-hint-2")
    view |> element("#reader-mobile-ask") |> render_click()
    assert has_element?(view, "#reader-answer-drawer-2 textarea")
    assert has_element?(view, "#answer-context-answer-actions-2", "Practice")
    assert has_element?(view, "#selection-input-form-answer-actions-2-sharing-hint", "public")
    refute has_element?(view, "#reader-answer-drawer-3 textarea")
    render_hook(view, "reader_node_viewed", %{"id" => "3"})
    view |> element("#reader-mobile-ask") |> render_click()
    assert_push_event(view, "focus_reader_composer", %{id: "3"})
    assert has_element?(view, "#reader-answer-drawer-3 textarea")
    view |> element("#reader-ask-2") |> render_click()
    assert has_element?(view, "#reader-answer-drawer-2 textarea")
    {:ok, linked, _} = live(conn, ~p"/g/#{graph.slug}?node=2&ask=true")
    assert has_element?(linked, "#reader-answer-drawer-2 textarea")
    refute has_element?(linked, "#reader-answer-drawer-3 textarea")
  end

  test "personal annotations stay separate across readers, grid, API and live updates", %{
    conn: conn,
    graph: graph,
    user: user,
    guest_conn: guest
  } do
    alias Dialectic.Highlights
    other = user_fixture()
    other_conn = log_in_user(guest, other)

    attrs = %{
      mudg_id: graph.title,
      node_id: "2",
      text_source_type: "node",
      selection_start: 0,
      selection_end: 7,
      selected_text_snapshot: "Explain",
      created_by_user_id: user.id
    }

    {:ok, first} = Highlights.create_highlight(attrs)
    {:ok, _} = Highlights.update_highlight(first, %{note: "Personal reminder"})
    {:ok, owner_view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    assert has_element?(owner_view, "#highlight-card-#{first.id}", "Personal reminder")
    {:ok, other_view, _} = live(other_conn, ~p"/g/#{graph.slug}?node=2")
    {:ok, grid, _} = live(other_conn, ~p"/g/#{graph.slug}/graph?node=2")
    {:ok, signed_out, _} = live(guest, ~p"/g/#{graph.slug}?node=2")

    {:ok, second} =
      Highlights.create_highlight(%{
        attrs
        | selection_start: 8,
          selection_end: 10,
          selected_text_snapshot: "it"
      })

    assert has_element?(owner_view, "#highlight-card-#{second.id}")

    for view <- [other_view, grid, signed_out] do
      refute has_element?(view, "#highlight-card-#{first.id}")
      refute has_element?(view, "#highlight-card-#{second.id}")
    end

    {:ok, same_range} = Highlights.create_highlight(%{attrs | created_by_user_id: other.id})
    assert has_element?(other_view, "#highlight-card-#{same_range.id}")
    assert has_element?(grid, "#highlight-card-#{same_range.id}")

    assert Highlights.get_highlight_for_selection(graph.title, "2", 0, 7, other.id).id ==
             same_range.id

    response =
      get(other_conn, ~p"/api/highlights?#{[mudg_id: graph.title, created_by_user_id: user.id]}")

    assert [%{"id" => id, "note" => nil}] = json_response(response, 200)["data"]
    assert id == same_range.id
    {:ok, linked, _} = live(guest, ~p"/g/#{graph.slug}?node=2&highlight=#{first.id}")
    refute has_element?(linked, "#highlight-card-#{first.id}")

    assert_push_event(linked, "highlights_loaded", %{
      highlights: [%{selected_text_snapshot: "Explain", links: []}]
    })
  end

  test "a signed-in contributor posts to the chosen answer, independently of the current reader node",
       %{
         conn: conn,
         graph: graph,
         user: user
       } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=3")
    {:ok, other_reader, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    before_ids = GraphManager.vertices(graph.title)
    submit(view, %{"action" => "comment", "input" => "  My own thinking  "})
    assert_push_event(view, "selection:result", %{request_id: "answer-test", status: "ok"})
    [comment] = created(graph, before_ids)
    assert comment.class == "user"
    assert comment.content == "My own thinking"
    assert comment.source_text == nil
    assert comment.user == user.email
    assert Enum.map(comment.parents, & &1.id) == ["2"]
    assert_patch(view, ~p"/g/#{graph.slug}?node=#{comment.id}")
    assert has_element?(view, "#reading-node-#{comment.id}")
    assert has_element?(other_reader, "#outline-node-#{comment.id}")
    refute has_element?(view, "#reader-view-new-thoughts")
    assert Dialectic.Highlights.list_highlights_with_links(mudg_id: graph.title) == []
    refute_enqueued(worker: Dialectic.Workers.LocalWorker, args: %{graph: graph.title})
  end

  test "asking uses the whole answer and displays completion in the reader", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    before_ids = GraphManager.vertices(graph.title)
    submit(view, %{"action" => "ask_question", "input" => "How can I test this?"})
    assert_push_event(view, "selection:result", %{status: "ok"})
    nodes = created(graph, before_ids)
    question = Enum.find(nodes, &(&1.class == "question"))
    answer = Enum.find(nodes, &(&1.class == "answer"))
    assert question.content == "How can I test this?"
    assert Enum.map(question.parents, & &1.id) == ["2"]
    assert Enum.map(answer.parents, & &1.id) == [question.id]
    assert Enum.all?(nodes, &is_nil(&1.source_text))
    assert Dialectic.Highlights.list_highlights_with_links(mudg_id: graph.title) == []
    assert_patch(view, ~p"/g/#{graph.slug}?node=#{answer.id}")
    assert has_element?(view, "#reader-generation-#{answer.id}[role='status']")
    refute has_element?(view, "#reader-view-new-thoughts")

    assert has_element?(
             view,
             "#reader-generation-status-#{answer.id}[phx-hook='GenerationStatus']"
           )

    assert_enqueued(
      worker: Dialectic.Workers.LocalWorker,
      args: %{
        graph: graph.title,
        to_node: answer.id,
        live_view_topic: "graph_update:#{graph.title}"
      }
    )

    GraphManager.set_node_content(
      graph.title,
      answer.id,
      "## Starting to write\nA partial response"
    )

    send(view.pid, {:other_user_change, self()})
    assert has_element?(view, "#reader-generation-status-#{answer.id}")
    refute has_element?(view, "#outline-markdown-body-#{answer.id}")

    {:ok, reloaded, _} = live(conn, ~p"/g/#{graph.slug}?node=#{answer.id}")
    assert has_element?(reloaded, "#reader-generation-status-#{answer.id}")

    GraphManager.set_node_content(graph.title, answer.id, "## A test\nTry recalling it tomorrow.")

    Phoenix.PubSub.broadcast(
      Dialectic.PubSub,
      "graph_update:#{graph.title}",
      {:llm_request_complete, answer.id}
    )

    assert has_element?(view, "#reading-node-#{answer.id} h2", "A test")
    refute has_element?(view, "#reader-generation-#{answer.id}")
    refute has_element?(view, "#reader-generation-status-#{answer.id}")
    refute has_element?(reloaded, "#reader-generation-status-#{answer.id}")
    assert has_element?(reloaded, "#outline-markdown-body-#{answer.id}")
  end

  test "branch cards show progress while both sides are being generated", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    before_ids = GraphManager.vertices(graph.title)
    submit(view, %{"action" => "pros_cons"})
    nodes = created(graph, before_ids)

    for node <- nodes do
      assert has_element?(view, "#next-choice-#{node.id}-loading[role='status']")

      GraphManager.set_node_content(
        graph.title,
        node.id,
        "## A perspective\nA completed response."
      )

      Phoenix.PubSub.broadcast(
        Dialectic.PubSub,
        "graph_update:#{graph.title}",
        {:llm_request_complete, node.id}
      )

      refute has_element?(view, "#next-choice-#{node.id}-loading")
    end
  end

  test "legacy flags preserve visible branches and resolve only the live follow-up answer", %{
    conn: conn,
    graph: graph
  } do
    [root, original, last] = graph.data["nodes"]

    question = %{
      last
      | "class" => "question",
        "content" => "Why?",
        "deleted" => "false",
        "compound" => "false"
    }

    answer = %{last | "id" => "4", "deleted" => nil, "compound" => "false"}
    deleted = %{last | "id" => "5", "deleted" => "true"}
    group = %{last | "id" => "6", "compound" => "true"}

    edges =
      for id <- ~w(4 5 6), do: %{"data" => %{"id" => "3_#{id}", "source" => "3", "target" => id}}

    data = %{
      "nodes" => [root, original, question, answer, deleted, group],
      "edges" => graph.data["edges"] ++ edges
    }

    graph |> Ecto.Changeset.change(data: data) |> Dialectic.Repo.update!()

    {:ok, grid, _} = live(conn, ~p"/g/#{graph.slug}/graph?node=2")
    assert has_element?(grid, "#grid-child-3")
    assert DialecticWeb.GridJourney.branch_ids(graph.title, "3") == ["3", "4"]
    grid |> element("#grid-overview-toggle") |> render_click()
    assert has_element?(grid, "#grid-overview-node-3")
    assert has_element?(grid, "#grid-overview-node-4")
    refute has_element?(grid, "#grid-overview-node-5")
    refute has_element?(grid, "#grid-overview-node-6")
    render_click(grid, "open_existing_question", %{"id" => "3"})
    assert has_element?(grid, "#cy[data-node='4']")

    {:ok, reader, _} = live(conn, ~p"/g/#{graph.slug}?node=2")

    assert has_element?(
             reader,
             ~s(#outline-markdown-body-2[data-existing-follow-up-questions*='"id":"3"'])
           )

    render_click(reader, "open_existing_question", %{"id" => "3"})
    assert_patch(reader, ~p"/g/#{graph.slug}?node=4")
  end

  test "suggested questions use their own answer context and open progress inline", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=3")
    before_ids = GraphManager.vertices(graph.title)

    assert has_element?(
             view,
             "#outline-markdown-body-2[data-follow-up-node-id='2'][data-enhance-follow-up-questions='true'][phx-update='ignore']"
           )

    render_click(view, "reply-and-answer", %{
      "node_id" => "2",
      "vertex" => %{"content" => "How can I practise this?"}
    })

    nodes = created(graph, before_ids)
    question = Enum.find(nodes, &(&1.class == "question"))
    answer = Enum.find(nodes, &(&1.class == "answer"))
    assert question.content == "How can I practise this?"
    assert Enum.map(question.parents, & &1.id) == ["2"]
    assert_patch(view, ~p"/g/#{graph.slug}?node=#{answer.id}")
    assert has_element?(view, "#reader-generation-status-#{answer.id}")

    assert has_element?(
             view,
             ~s(#outline-markdown-body-2[data-existing-follow-up-questions*='"id":"#{question.id}"'])
           )

    render_click(view, "open_existing_question", %{"id" => question.id})
    assert_patch(view, ~p"/g/#{graph.slug}?node=#{answer.id}")

    assert_enqueued(
      worker: Dialectic.Workers.LocalWorker,
      args: %{graph: graph.title, to_node: answer.id}
    )
  end

  test "suggested questions reject missing targets and empty input", %{conn: conn, graph: graph} do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    before_ids = GraphManager.vertices(graph.title)

    for {node_id, content} <- [{"missing", "Why?"}, {"1", "Why?"}, {"2", "  "}] do
      render_click(view, "reply-and-answer", %{
        "node_id" => node_id,
        "vertex" => %{"content" => content}
      })
    end

    assert GraphManager.vertices(graph.title) == before_ids
    refute_enqueued(worker: Dialectic.Workers.LocalWorker, args: %{graph: graph.title})
  end

  test "the reader discovers an answer started from the grid", %{conn: conn, graph: graph} do
    {:ok, grid, _} = live(conn, ~p"/g/#{graph.slug}/graph?node=2&focus=ask")
    before_ids = GraphManager.vertices(graph.title)

    grid
    |> form("#global-chat-form", %{"vertex" => %{"content" => "How can I test this?"}})
    |> render_submit()

    answer = Enum.find(created(graph, before_ids), &(&1.class == "answer"))
    {:ok, reader, _} = live(conn, ~p"/g/#{graph.slug}?node=#{answer.id}")
    assert has_element?(reader, "#reader-generation-status-#{answer.id}")

    GraphManager.set_node_content(graph.title, answer.id, "## A test\nTry it tomorrow.")
    [job] = all_enqueued(worker: Dialectic.Workers.LocalWorker, args: %{graph: graph.title})
    job |> Ecto.Changeset.change(state: "completed") |> Dialectic.Repo.update!()
    send(grid.pid, {:llm_request_complete, answer.id})
    render(grid)
    refute has_element?(reader, "#reader-generation-status-#{answer.id}")
    assert has_element?(reader, "#outline-markdown-body-#{answer.id}", "Try it tomorrow.")
  end

  test "an open reader discovers late queued work and clears cancelled work", %{
    conn: conn,
    graph: graph
  } do
    GraphManager.get_graph(graph.title)
    GraphManager.set_node_content(graph.title, "2", "")
    {:ok, reader, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    refute has_element?(reader, "#reader-generation-status-2")

    {:ok, job} =
      Dialectic.Responses.RequestQueue.add(
        "Explain this",
        "SYSTEM",
        "2",
        graph.title,
        "graph_update:another-grid-session"
      )

    assert has_element?(reader, "#reader-generation-status-2")
    GraphManager.set_node_content(graph.title, "2", "## Starting\nA partial response")
    send(reader.pid, {:other_user_change, self()})
    assert has_element?(reader, "#reader-generation-status-2")
    refute has_element?(reader, "#outline-markdown-body-2")

    Oban.cancel_job(job.id)
    send(reader.pid, :refresh_pending_responses)
    refute has_element?(reader, "#reader-generation-status-2")
    assert has_element?(reader, "#outline-markdown-body-2", "A partial response")
  end

  test "cancelled work does not turn an empty answer into an active loader on reload", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    before_ids = GraphManager.vertices(graph.title)
    submit(view, %{"action" => "ask_question", "input" => "A follow-up"})
    answer = Enum.find(created(graph, before_ids), &(&1.class == "answer"))

    for job <- all_enqueued(worker: Dialectic.Workers.LocalWorker, args: %{graph: graph.title}) do
      Oban.cancel_job(job.id)
    end

    {:ok, reloaded, _} = live(conn, ~p"/g/#{graph.slug}?node=#{answer.id}")
    refute has_element?(reloaded, "#reader-generation-status-#{answer.id}")
    assert has_element?(reloaded, "#reader-generation-#{answer.id}", "No answer text yet")
  end

  test "signed-in attendees can request a learning plan", %{conn: conn, graph: graph, user: user} do
    {:ok, view, _} = live(log_in_user(conn, user), ~p"/g/#{graph.slug}?node=2")
    view |> element("#outline-reading-node-2-ask") |> render_click()
    form_id = "selection-input-form-answer-actions-2"

    assert has_element?(
             view,
             "##{form_id}-primary-actions ##{form_id}-guided-learning:not(:checked)"
           )

    refute has_element?(view, "##{form_id} details ##{form_id}-guided-learning")
    assert has_element?(view, "##{form_id}-ask [data-ask-label]", "Ask AI")
    assert has_element?(view, "##{form_id}-tools-heading", "Thinking tools")

    for action <- ~w(explain pros_cons related_ideas) do
      assert has_element?(
               view,
               "##{form_id}-tools-toolbar button[type='button'][data-selection-action='#{action}']"
             )
    end

    assert has_element?(
             view,
             "#selection-tools-popover-answer-actions-2[hidden] [data-selection-action='assumptions']"
           )

    refute has_element?(
             view,
             "#selection-tools-popover-answer-actions-2 ##{form_id}-tools-toolbar"
           )

    before_ids = GraphManager.vertices(graph.title)

    submit(view, %{
      "action" => "ask_question",
      "input" => "Help me practise",
      "guided_learning" => true
    })

    assert_push_event(view, "selection:result", %{status: "ok"})
    assert Enum.any?(created(graph, before_ids), &(&1.class == "learning_plan"))
  end

  test "bookmark toggles the same saved answer without changing reader position", %{
    conn: conn,
    graph: graph,
    user: user
  } do
    {:ok, view, _} = live(log_in_user(conn, user), ~p"/g/#{graph.slug}?node=2")
    before_ids = GraphManager.vertices(graph.title)
    submit(view, %{"action" => "bookmark"})
    assert_push_event(view, "selection:result", %{status: "ok", bookmarked: true})
    assert "2" in Dialectic.DbActions.Notes.list_noted_node_ids(graph.title, user)
    assert has_element?(view, "#reader-bookmark-node-2[aria-pressed='true']")
    assert has_element?(view, "#outline-detail[data-selected-reader-node-id='2']")
    submit(view, %{"action" => "bookmark"})
    assert_push_event(view, "selection:result", %{status: "ok", bookmarked: false})
    refute "2" in Dialectic.DbActions.Notes.list_noted_node_ids(graph.title, user)
    assert GraphManager.vertices(graph.title) == before_ids
    refute_enqueued(worker: Dialectic.Workers.LocalWorker, args: %{graph: graph.title})
  end

  for {action, classes} <-
        [
          {"explain", ["answer", "question"]},
          {"pros_cons", ["antithesis", "thesis"]},
          {"related_ideas", ["ideas"]}
        ] ++
          Enum.map(
            ~w(clarify assumptions counterexample implications blind_spots says_who who_disagrees steel_man what_if),
            &{&1, [&1]}
          ) do
    test "#{action} uses the answer context without creating passage highlights", %{
      conn: conn,
      graph: graph
    } do
      {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
      before_ids = GraphManager.vertices(graph.title)
      submit(view, %{"action" => unquote(action)})
      assert_push_event(view, "selection:result", %{status: "ok"})
      nodes = created(graph, before_ids)
      assert Enum.sort(Enum.map(nodes, & &1.class)) == unquote(classes)
      assert Enum.all?(nodes, &is_nil(&1.source_text))
      assert Dialectic.Highlights.list_highlights_with_links(mudg_id: graph.title) == []
      refute has_element?(view, "#reader-view-new-thoughts")

      for node <- nodes, node.class != "question" do
        assert_enqueued(
          worker: Dialectic.Workers.LocalWorker,
          args: %{graph: graph.title, to_node: node.id}
        )
      end
    end
  end

  test "asking keeps unread thoughts from other attendees and notifies their reader", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    {:ok, other_reader, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    before_ids = GraphManager.vertices(graph.title)
    submit(other_reader, %{"action" => "comment", "input" => "Another attendee's thought"})
    [thought] = created(graph, before_ids)
    assert has_element?(view, "#reader-view-new-thoughts", "1 new thought")

    before_ids = GraphManager.vertices(graph.title)
    submit(view, %{"action" => "ask_question", "input" => "How can we test this?"})
    question = Enum.find(created(graph, before_ids), &(&1.class == "question"))
    send(view.pid, {:other_user_change, self()})
    assert has_element?(view, "#reader-view-new-thoughts", "1 new thought")
    assert has_element?(other_reader, "#reader-view-new-thoughts", "1 new thought")

    view |> element("#reader-view-new-thoughts") |> render_click()
    assert_patch(view, ~p"/g/#{graph.slug}?node=#{thought.id}")
    other_reader |> element("#reader-view-new-thoughts") |> render_click()
    assert_patch(other_reader, ~p"/g/#{graph.slug}?node=#{question.id}")
  end

  test "invalid input, roots and missing answers are rejected", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    before_ids = GraphManager.vertices(graph.title)

    for params <- [
          %{"action" => "comment", "input" => "  "},
          %{"action" => "ask_question", "input" => ""},
          %{"action" => "comment", "nodeId" => "1", "input" => "No root comments"},
          %{"action" => "explain", "nodeId" => "missing"},
          %{"action" => "highlight_only"}
        ] do
      submit(view, params)
      assert_push_event(view, "selection:result", %{status: "error"})
    end

    GraphManager.update_vertex_fields(graph.title, "2", %{deleted: true})
    submit(view, %{"action" => "ask_question", "input" => "Deleted answer"})
    assert_push_event(view, "selection:result", %{status: "error"})
    assert GraphManager.vertices(graph.title) == before_ids
    refute_enqueued(worker: Dialectic.Workers.LocalWorker, args: %{graph: graph.title})
  end

  test "locked answers reject crafted submissions", %{conn: conn, graph: graph} do
    graph |> Ecto.Changeset.change(is_locked: true) |> Dialectic.Repo.update!()
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    refute has_element?(view, "#outline-reading-node-2-ask")
    before_ids = GraphManager.vertices(graph.title)

    assert has_element?(
             view,
             "#outline-markdown-body-2[data-enhance-follow-up-questions='false']"
           )

    render_click(view, "reply-and-answer", %{
      "node_id" => "2",
      "vertex" => %{"content" => "Blocked suggestion"}
    })

    send(
      view.pid,
      {:answer_action,
       %{
         "nodeId" => "2",
         "request_id" => "answer-test",
         "action" => "comment",
         "input" => "Blocked"
       }}
    )

    render(view)

    assert_push_event(view, "selection:result", %{
      status: "error",
      message: "This graph is locked"
    })

    assert GraphManager.vertices(graph.title) == before_ids
  end

  test "posting preserves private access tokens", %{conn: conn, graph: graph} do
    graph
    |> Ecto.Changeset.change(is_public: false, share_token: "reader-answer-token")
    |> Dialectic.Repo.update!()

    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2&token=reader-answer-token")
    before_ids = GraphManager.vertices(graph.title)
    submit(view, %{"action" => "comment", "input" => "Private thought"})
    [comment] = created(graph, before_ids)
    assert_patch(view, ~p"/g/#{graph.slug}?node=#{comment.id}&token=reader-answer-token")
  end

  test "only one answer drawer opens, and its disclosure button tracks hiding and switching", %{
    conn: conn,
    graph: graph
  } do
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}?node=2")
    view |> element("#outline-reading-node-2-ask") |> render_click()
    assert has_element?(view, "#reading-node-2 #answer-actions-2[data-presentation='drawer']")
    assert has_element?(view, "#selection-actions-focus-answer-actions-2[role='region']")
    refute has_element?(view, "#answer-actions-2 [phx-hook='Phoenix.FocusWrap']")
    assert has_element?(view, "dialog#selection-actions-modal-selection-actions")
    view |> element("#outline-reading-node-2-ask") |> render_click()
    assert has_element?(view, "#reader-answer-drawer-2[hidden]")
    refute has_element?(view, "#answer-actions-2")
    view |> element("#outline-reading-node-3-ask") |> render_click()
    assert has_element?(view, "#answer-actions-3")
    view |> element("#outline-reading-node-2-ask") |> render_click()
    assert has_element?(view, "#answer-actions-2")
    refute has_element?(view, "#answer-actions-3")
    render_hook(view, "close_answer_drawer", %{"node_id" => "3"})
    assert has_element?(view, "#answer-actions-2")
    render_hook(view, "close_answer_drawer", %{"node_id" => "2"})
    assert has_element?(view, "#outline-reading-node-2-ask[aria-expanded='false']")
  end

  defp submit(view, params) do
    unless has_element?(view, "#answer-actions-2") do
      view |> element("#outline-reading-node-2-ask") |> render_click()
    end

    view
    |> with_target("#answer-actions-2")
    |> render_hook("action", Map.merge(%{"nodeId" => "2", "request_id" => "answer-test"}, params))

    render(view)
  end

  defp created(graph, before_ids),
    do:
      Enum.map(
        GraphManager.vertices(graph.title) -- before_ids,
        &GraphActions.find_node(graph.title, &1)
      )
end
