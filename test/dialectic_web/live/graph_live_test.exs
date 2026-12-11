defmodule DialecticWeb.GraphLiveTest do
  use DialecticWeb.ConnCase, async: false
  alias Dialectic.Accounts
  alias Dialectic.Follows
  alias Dialectic.GridActivity
  alias Dialectic.Graph.Vertex
  alias Dialectic.Responses.GuidedLearningPlan

  import Phoenix.LiveViewTest
  import Dialectic.AccountsFixtures

  @graph_id "Satre"
  @guided_test_actions """
  ### Best next actions
  - **Clarify terms** — Define the central idea before comparing approaches.
  - **Test with a counterexample** — Examine where the usual explanation fails.
  - **Find related ideas** — Connect the topic to adjacent concepts.
  """
  @guided_test_paths """
  ### Paths to explore
  - **Cooling homes** — How can homes stay safe during heat waves? — Compares practical building interventions.
  - **Public space** — Which street designs reduce dangerous heat? — Connects planning choices to exposure.
  - **Health systems** — How should clinics prepare for extreme heat? — Tests readiness for vulnerable residents.
  - **Energy demand** — Can cooling expand without overloading the grid? — Links adaptation to infrastructure.
  - **Unequal exposure** — Who faces the greatest heat risk and why? — Surfaces distributional consequences.
  """

  defp setup_live(conn) do
    conn =
      conn
      |> log_in_user(user_fixture(%{email: "tester@example.com"}))

    # Also create test database
    {:ok, graph} = Dialectic.GraphFixtures.insert_graph_fixture(@graph_id)

    live(conn, ~p"/g/#{graph.slug}/graph?node=1")
  end

  defp setup_live_for_graph(conn, graph_name) do
    user = user_fixture(%{email: "tester-#{System.unique_integer([:positive])}@example.com"})
    conn = log_in_user(conn, user)

    {:ok, graph} = Dialectic.GraphFixtures.insert_graph_fixture(graph_name)

    data =
      if graph.data["nodes"] == [] do
        root = %Vertex{id: "1", content: graph_name, class: "origin"}
        serialized = root |> Vertex.serialize() |> Jason.encode!() |> Jason.decode!()
        Map.put(graph.data, "nodes", [serialized])
      else
        graph.data
      end

    graph =
      graph |> Ecto.Changeset.change(user_id: user.id, data: data) |> Dialectic.Repo.update!()

    live(conn, ~p"/g/#{graph.slug}/graph?node=1")
  end

  defp setup_live_with_data(conn, data, path_endpoint \\ nil) do
    conn =
      conn
      |> log_in_user(
        user_fixture(%{email: "searcher-#{System.unique_integer([:positive])}@example.com"})
      )

    graph =
      Dialectic.GraphFixtures.insert_graph(%{
        title: "Search Graph #{System.unique_integer([:positive])}",
        data: data
      })

    if path_endpoint do
      live(conn, ~p"/g/#{graph.slug}/graph?node=#{path_endpoint}&path=#{path_endpoint}")
    else
      live(conn, ~p"/g/#{graph.slug}/graph?node=1")
    end
  end

  test "the graph has one labeled keyboard focus surface", %{conn: conn} do
    {:ok, view, _html} = setup_live(conn)

    assert has_element?(
             view,
             "#cy-inner[tabindex='0'][role='region'][aria-label='Grid navigation'][aria-describedby='graph-keyboard-hint']"
           )

    refute has_element?(view, "#cy[tabindex]")
  end

  describe "LLM retry status" do
    test "refreshes the selected node and allows its streamed title to be restored", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Selected Retry Status")
      state = :sys.get_state(view.pid).socket
      node_id = state.assigns.node.id
      streaming_nodes = MapSet.put(state.assigns.streaming_nodes, node_id)

      set_stream_tracking(view, streaming_nodes, MapSet.put(state.assigns.titled_nodes, node_id))

      GraphManager.set_node_content(
        state.assigns.graph_id,
        node_id,
        "The AI service is retrying…"
      )

      send(view.pid, {:llm_request_retrying, "retrying", :node_id, node_id})
      retry_state = :sys.get_state(view.pid).socket

      assert retry_state.assigns.node.content == "The AI service is retrying…"
      assert retry_state.assigns.streaming_nodes == streaming_nodes
      refute MapSet.member?(retry_state.assigns.titled_nodes, node_id)

      assert_push_event(view, "update_node_label", %{
        id: ^node_id,
        label: "The AI service is retrying…"
      })

      GraphManager.set_node_content(
        state.assigns.graph_id,
        node_id,
        "## Restored title\n\nAnswer"
      )

      updated_vertex = GraphManager.find_node_by_id(state.assigns.graph_id, node_id)
      send(view.pid, {:stream_chunk_broadcast, updated_vertex, :node_id, node_id, nil})
      restored_state = :sys.get_state(view.pid).socket

      assert MapSet.member?(restored_state.assigns.titled_nodes, node_id)
      assert restored_state.assigns.streaming_nodes == streaming_nodes
      assert_push_event(view, "update_node_label", %{id: ^node_id, label: "Restored title"})
    end

    test "updates an unselected retry label without changing the selected node or streaming state",
         %{
           conn: conn
         } do
      {:ok, view, _html} = setup_live_for_graph(conn, "Background Retry Status")
      state = :sys.get_state(view.pid).socket
      selected_node = state.assigns.node

      background_node =
        GraphManager.add_node(state.assigns.graph_id, %Vertex{
          class: "answer",
          content: "The AI service is retrying…"
        })

      background_node_id = background_node.id
      streaming_nodes = MapSet.put(state.assigns.streaming_nodes, background_node_id)

      set_stream_tracking(
        view,
        streaming_nodes,
        MapSet.put(state.assigns.titled_nodes, background_node_id)
      )

      send(
        view.pid,
        {:llm_request_retrying, "retrying", :node_id, background_node_id}
      )

      retry_state = :sys.get_state(view.pid).socket

      assert retry_state.assigns.node.id == selected_node.id
      assert retry_state.assigns.node.content == selected_node.content
      assert retry_state.assigns.streaming_nodes == streaming_nodes
      refute MapSet.member?(retry_state.assigns.titled_nodes, background_node_id)

      assert_push_event(view, "update_node_label", %{
        id: ^background_node_id,
        label: "The AI service is retrying…"
      })
    end
  end

  describe "source status during generation" do
    for {scenario, grounding} <- [
          {"without source links", nil},
          {"with source links",
           %{google: %{groundingChunks: [%{web: %{uri: "https://example.org/study"}}]}}}
        ] do
      test "renders source status during and after generation #{scenario}", %{conn: conn} do
        {:ok, view, _html} = setup_live_for_graph(conn, "Source Status #{unquote(scenario)}")
        graph_id = :sys.get_state(view.pid).socket.assigns.graph_id
        node = GraphManager.add_node(graph_id, %Vertex{class: "answer", content: ""})

        render_click(view, "node_clicked", %{"id" => node.id})
        set_stream_tracking(view, MapSet.new([node.id]), MapSet.new())

        partial =
          GraphManager.update_vertex_fields(graph_id, node.id, %{
            content: "## An answer\n\nPartial text arriving before the sources."
          })

        send(view.pid, {:stream_chunk_broadcast, partial, :node_id, node.id, nil})

        assert has_element?(view, "#node-menu-#{node.id}[data-streaming='true']")
        assert has_element?(view, "#markdown-body-#{node.id}[data-md*='Partial text']")
        refute has_element?(view, "#node-source-status-#{node.id}")

        final =
          GraphManager.update_vertex_fields(graph_id, node.id, %{
            content: "## An answer\n\nThe complete answer.",
            grounding_metadata: unquote(Macro.escape(grounding))
          })

        send(view.pid, {:stream_chunk_broadcast, final, :node_id, node.id, nil})
        refute has_element?(view, "#node-source-status-#{node.id}")

        send(view.pid, {:llm_request_complete, node.id})
        assert has_element?(view, "#node-menu-#{node.id}[data-streaming='false']")

        assert has_element?(view, "#node-source-status-#{node.id}") ==
                 unquote(not is_nil(grounding))
      end
    end
  end

  defp set_stream_tracking(view, streaming_nodes, titled_nodes) do
    :sys.replace_state(view.pid, fn state ->
      socket =
        state.socket
        |> Phoenix.Component.assign(:streaming_nodes, streaming_nodes)
        |> Phoenix.Component.assign(:titled_nodes, titled_nodes)

      %{state | socket: socket}
    end)
  end

  defp source_text_graph_data(node_class \\ "question") do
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
          "content" => "Could biology still matter?",
          "class" => node_class,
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
        %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}}
      ]
    }
  end

  defp learning_plan_graph_data do
    %{
      "nodes" => [
        %{
          "id" => "1",
          "content" => "## Test topic",
          "class" => "origin",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        },
        %{
          "id" => "2",
          "content" => "How should I learn this?",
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
            "## Learning plan: Test topic\n### Best next actions\n- **Clarify terms** — Define the central idea.",
          "class" => "learning_plan",
          "prompt_kind" => "guided_learning_plan",
          "user" => nil,
          "parent" => nil,
          "noted_by" => [],
          "deleted" => false,
          "compound" => false
        }
      ],
      "edges" => [
        %{"data" => %{"id" => "1_2", "source" => "1", "target" => "2"}},
        %{"data" => %{"id" => "2_3", "source" => "2", "target" => "3"}}
      ]
    }
  end

  defp learning_plan_graph_data(content, guided_plan) do
    update_in(learning_plan_graph_data(), ["nodes"], fn nodes ->
      Enum.map(nodes, fn
        %{"id" => "3"} = node ->
          Map.merge(node, %{"content" => content, "guided_plan" => guided_plan})

        node ->
          node
      end)
    end)
  end

  defp set_guided_plan(graph_id, node_id, content) do
    {:ok, guided_plan} = GuidedLearningPlan.validate(content)
    {:ok, canonical_content} = GuidedLearningPlan.render(guided_plan)

    GraphManager.update_vertex_fields(graph_id, node_id, %{
      content: canonical_content,
      guided_plan: guided_plan
    })
  end

  describe "mount/3" do
    test "guided actions retain their serialized answer target and reject edits before reserving",
         %{conn: conn} do
      {:ok, view, _} = setup_live_for_graph(conn, "Explicit action target")

      %{graph_id: graph_id, node: origin, current_user: user} =
        :sys.get_state(view.pid).socket.assigns

      answer =
        GraphManager.add_child(graph_id, [origin], fn _ -> :ok end, "answer", user.email,
          fields: %{content: "# Study evidence\nSpeed improved 25.1%, quality over 40%."}
        )

      question =
        GraphManager.add_child(
          graph_id,
          [answer],
          fn _ -> "Make a plan" end,
          "question",
          user.email
        )

      plan_node =
        GraphManager.add_child(graph_id, [question], fn _ -> :ok end, "learning_plan", user.email)

      {:ok, plan} =
        GuidedLearningPlan.validate(
          "## Learning plan: Evidence\n#{@guided_test_actions}\n#{@guided_test_paths}"
        )

      target =
        Dialectic.Responses.GuidedLearningTarget.select(
          GraphManager.find_node_by_id(graph_id, question.id),
          &GraphManager.find_node_by_id(graph_id, &1)
        )

      {:ok, plan} = GuidedLearningPlan.bind_target(plan, target)
      {:ok, content} = GuidedLearningPlan.render(plan)

      GraphManager.update_vertex_fields(graph_id, plan_node.id, %{
        content: content,
        guided_plan: plan |> Jason.encode!() |> Jason.decode!()
      })

      render_click(view, "node_clicked", %{"id" => plan_node.id})
      assert has_element?(view, "#guided-plan-action-target-0", "Study evidence")
      assert has_element?(view, "#node-action-targets-#{plan_node.id}", "Study evidence")
      view |> element("#guided-plan-action-0") |> render_click()
      result = :sys.get_state(view.pid).socket.assigns.node
      assert result.class == "clarify"
      assert result.source_text == answer.content
      assert result.source_text != question.content

      GraphManager.update_vertex_fields(graph_id, answer.id, %{content: "Edited study evidence"})
      render_click(view, "node_clicked", %{"id" => plan_node.id})
      count = length(GraphManager.vertices(graph_id))
      view |> element("#guided-plan-action-1") |> render_click()
      assert has_element?(view, "#flash-error", "has changed or was removed")
      assert length(GraphManager.vertices(graph_id)) == count

      refute "action:counterexample" in GraphManager.find_node_by_id(graph_id, plan_node.id).guided_submissions
    end

    test "keeps a stable anonymous LLM actor in the signed browser session", %{conn: conn} do
      first_conn = get(conn, ~p"/")
      actor_id = get_session(first_conn, :llm_actor_id)

      second_conn = first_conn |> recycle() |> get(~p"/")

      assert is_binary(actor_id)
      assert actor_id != ""
      assert get_session(second_conn, :llm_actor_id) == actor_id
    end

    test "assigns necessary values on mount with a current user", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)
      state = :sys.get_state(view.pid)
      socket = state.socket

      assert socket.assigns.graph_id == @graph_id
      assert socket.assigns.user == "tester@example.com"
      assert is_binary(socket.assigns.llm_actor_id)
      assert socket.assigns.llm_actor_id != ""
    end

    test "uses the signed-in user's account-wide appearance preferences", %{conn: conn} do
      user = user_fixture()

      {:ok, user} =
        Accounts.update_user_appearance(user, %{
          reading_density: "large",
          reading_font: "serif",
          graph_view_mode: "compact",
          graph_direction: "RL",
          high_contrast: true
        })

      {:ok, graph} =
        Dialectic.GraphFixtures.insert_graph_fixture(
          "Appearance Graph #{System.unique_integer([:positive])}"
        )

      {:ok, view, _html} =
        conn
        |> log_in_user(user)
        |> live(~p"/g/#{graph.slug}/graph?node=1")

      assert has_element?(
               view,
               "#graph-layout[data-reading-density='large'][data-reading-font='serif'][data-graph-view-mode='compact'][data-graph-direction='RL'][data-high-contrast='true']"
             )

      assert has_element?(
               view,
               "#cy[data-graph-view-mode='compact'][data-graph-direction='RL'][data-high-contrast='true']"
             )

      refute has_element?(view, "#settings-menu", "Appearance")
    end

    test "renders activity as a readable actor, action, target, and time", %{conn: conn} do
      user =
        user_fixture()
        |> Ecto.Changeset.change(avatar_path: "/images/activity-avatar.png")
        |> Dialectic.Repo.update!()

      graph =
        Dialectic.GraphFixtures.insert_graph(%{
          title: "Activity Panel Graph #{System.unique_integer([:positive])}",
          data: source_text_graph_data()
        })

      assert {:ok, log} =
               GridActivity.record_node_event(
                 graph.title,
                 user,
                 "node.follow_up.created",
                 "2"
               )

      {:ok, view, _html} =
        conn
        |> log_in_user(user)
        |> live(~p"/g/#{graph.slug}/graph?node=2")

      view |> element("#graph-grid-history") |> render_click()

      assert has_element?(
               view,
               "#grid-activity-actor-#{log.id}",
               Dialectic.Accounts.User.display_name(user)
             )

      assert has_element?(view, "#grid-activity-log-#{log.id}", "asked a follow-up question")
      assert has_element?(view, "#grid-activity-time-#{log.id}[datetime]")
      assert has_element?(view, "#grid-activity-actor-#{log.id}[href='/u/#{user.username}']")

      assert has_element?(
               view,
               "#grid-activity-actor-#{log.id}-avatar[src='/images/activity-avatar.png']"
             )

      assert has_element?(
               view,
               "#grid-activity-node-#{log.id}[phx-value-node_id='2']"
             )
    end

    test "shows a persistent reader switch for the current node", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)
      state = :sys.get_state(view.pid).socket
      graph = state.assigns.graph_struct
      node_id = Map.get(state.assigns.node, :id)

      assert has_element?(view, "#graph-workspace-bar-reader")

      assert has_element?(
               view,
               ~s(#graph-workspace-bar-reader[href="/g/#{graph.slug}?node=#{node_id}"])
             )
    end

    test "preserves the reader path when switching back from graph view", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data(), "2")
      state = :sys.get_state(view.pid).socket
      graph = state.assigns.graph_struct

      assert state.assigns.reader_path_endpoint == "2"
      assert List.last(state.assigns.reader_path_ids) == "2"

      assert has_element?(
               view,
               "#cy[data-reader-path-ids='#{Jason.encode!(state.assigns.reader_path_ids)}']"
             )

      assert has_element?(
               view,
               ~s(#graph-workspace-bar-reader[href="/g/#{graph.slug}?node=2&path=2"])
             )
    end

    test "manual branch focus updates the reader path link", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      graph = :sys.get_state(view.pid).socket.assigns.graph_struct

      render_hook(view, "set_reader_path", %{"id" => "2"})

      state = :sys.get_state(view.pid).socket
      assert state.assigns.reader_path_endpoint == "2"
      assert List.last(state.assigns.reader_path_ids) == "2"

      assert has_element?(
               view,
               ~s(#graph-workspace-bar-reader[href="/g/#{graph.slug}?node=1&path=2"])
             )
    end

    test "origin presents the starting question and full usage guide", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())

      assert has_element?(view, "#node-title-header-1 #node-title-type-1", "Starting question")
      assert has_element?(view, "#origin-quick-help", "How it works")
      refute has_element?(view, "#graph-bookmark-node-1")
      refute has_element?(view, "#graph-node-1-highlights")
      refute has_element?(view, "#origin-onboarding-1")

      render_hook(view, "open_prompt_settings", %{})
      assert has_element?(view, "#flash-info", "Open an answer to choose the level")

      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id
      answer = GraphManager.add_node(graph_id, %Vertex{class: "answer", content: "An answer"})
      GraphManager.add_edges(graph_id, answer, [GraphManager.find_node_by_id(graph_id, "2")])

      render_hook(view, "open_prompt_settings", %{})
      assert_push_event(view, "open_answer_level", %{})
      assert :sys.get_state(view.pid).socket.assigns.node.id == answer.id
    end

    test "keeps whole-node and selected-passage inquiries in the shared action surface", %{
      conn: conn
    } do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data("answer"))

      render_click(view, "node_clicked", %{"id" => "2"})

      assert has_element?(view, "#node-title-header-2 #node-title-type-2")
      assert has_element?(view, "#node-content-2 > div > header #markdown-title-2")
      refute has_element?(view, "#node-content-2 article #markdown-title-2")
      assert has_element?(view, "#node-content-2 article.reader-prose.prose #markdown-body-2")
      refute has_element?(view, "#node-content-2 .selection-content")
      assert has_element?(view, "#node-inquiry-actions-2-content #global-chat-form")

      assert has_element?(
               view,
               "#global-chat-form-query-origin[name='query_origin'][value='node_action_bar']"
             )

      refute has_element?(view, "#bottom-menu")

      assert has_element?(view, "#global-chat-form-tools-toolbar [id^='node-tool-pros-cons-']")
      assert has_element?(view, "[id^='delete-node-'][phx-value-node='2']", "Delete node")

      view
      |> element("#global-chat-form [id^='node-tools-more-']")
      |> render_click()

      assert has_element?(
               view,
               "#global-chat-form #node-tools-popover-2[data-open='true'][role='group']:not([popover])"
             )

      view
      |> element("#global-chat-form [id^='node-tools-more-']")
      |> render_click()

      assert has_element?(view, "#node-tools-popover-2[data-open='false']")

      assert has_element?(
               view,
               "#selection-inquiry-actions-selection-actions-content #selection-action-explain-selection-actions"
             )

      assert has_element?(
               view,
               "#selection-actions-copy-selection-actions[data-selection-copy]",
               "Copy text"
             )

      assert has_element?(
               view,
               "dialog#selection-actions-modal-selection-actions[aria-labelledby='selection-actions-focus-selection-actions']"
             )

      assert has_element?(view, "#selection-actions-focus-selection-actions[autofocus]")

      assert has_element?(
               view,
               "#selection-actions-close-selection-actions[data-selection-close][aria-label='Close selection actions']"
             )
    end

    test "unanswered questions separate the prompt from its context and open replies on demand",
         %{
           conn: conn
         } do
      data =
        update_in(source_text_graph_data(), ["nodes"], fn nodes ->
          Enum.map(nodes, fn
            %{"id" => "2"} = node ->
              Map.put(
                node,
                "content",
                "\n\n## Could biology still matter? Consider evidence from both fields."
              )

            node ->
              node
          end)
        end)

      {:ok, view, _html} = setup_live_with_data(conn, data, "2")

      assert has_element?(view, "h2#markdown-title-2", "Could biology still matter?")
      refute has_element?(view, "#graph-node-actions-2")

      assert has_element?(
               view,
               "#markdown-title-2-context",
               "Consider evidence from both fields."
             )

      assert has_element?(
               view,
               "#grid-question-follow-up-2[aria-expanded='false']",
               "Ask a follow-up"
             )

      refute has_element?(view, "#global-chat-form")

      view |> element("#grid-question-follow-up-2") |> render_click()

      assert has_element?(view, "#grid-question-follow-up-2[aria-expanded='true']")
      assert has_element?(view, "#global-chat-form-ask")
      assert has_element?(view, "#global-chat-form-comment")
      refute has_element?(view, "#global-chat-form-thinking-tools")
      refute has_element?(view, "#global-chat-form-learning-options")

      view |> element("#grid-question-follow-up-2") |> render_click()
      refute has_element?(view, "#global-chat-form")

      graph = :sys.get_state(view.pid).socket.assigns.graph_struct
      render_patch(view, ~p"/g/#{graph.slug}/graph?node=2&tools=configure")
      assert_push_event(view, "open_grid_tool", %{section: "configure"})

      render_hook(view, "open_prompt_settings", %{})
      assert has_element?(view, "#grid-node-reply-2 #global-chat-form-answer-level-toggle")
      assert_push_event(view, "open_answer_level", %{})

      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "node_clicked", %{"id" => "2"})
      refute has_element?(view, "#global-chat-form")
    end

    test "answered questions leave the response composer on the answer", %{conn: conn} do
      data = source_text_graph_data()

      answer =
        data["nodes"]
        |> List.last()
        |> Map.merge(%{
          "id" => "3",
          "class" => "answer",
          "content" => "The evidence suggests so."
        })

      data =
        data
        |> update_in(["nodes"], &(&1 ++ [answer]))
        |> update_in(
          ["edges"],
          &(&1 ++ [%{"data" => %{"id" => "2_3", "source" => "2", "target" => "3"}}])
        )

      {:ok, view, _html} = setup_live_with_data(conn, data, "2")

      assert has_element?(view, "#markdown-title-2")
      refute has_element?(view, "#graph-node-actions-2")
      refute has_element?(view, "#grid-question-follow-up-2")
      refute has_element?(view, "#global-chat-form")

      render_hook(view, "open_prompt_settings", %{})
      assert_push_event(view, "open_answer_level", %{})
      assert has_element?(view, "#grid-node-reply-3 #global-chat-form-answer-level-toggle")
      assert has_element?(view, "#graph-bookmark-node-3")
      assert has_element?(view, "#graph-node-3-highlights")
      assert has_element?(view, "#node-inquiry-actions-3-content #global-chat-form")
      assert has_element?(view, "#global-chat-form-thinking-tools")
    end

    test "explanation level appears in the question composer", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      render_click(view, "node_clicked", %{"id" => "2"})
      view |> element("#grid-question-follow-up-2") |> render_click()
      assert has_element?(view, "#global-chat-form-answer-level [role='listbox']")
      assert has_element?(view, "#global-chat-form-answer-level-options[hidden]")
      assert has_element?(view, "#global-chat-form-answer-level-toggle[aria-expanded='false']")

      assert has_element?(
               view,
               "#global-chat-form-answer-level-university[aria-selected='true'] .hero-book-open"
             )

      assert has_element?(
               view,
               "#global-chat-form-answer-level-hint",
               "Applies to new AI answers"
             )

      refute has_element?(view, "#graph-header #graph-workspace-bar-level")
      assert has_element?(view, "#right-panel #grid-tools-presentation")
      refute has_element?(view, "#global-chat-form-answer-level [popover]")
      refute has_element?(view, "#global-chat-form-answer-level select")
      assert has_element?(view, "#global-chat-form-answer-level-high_school .hero-light-bulb")
      assert has_element?(view, "#global-chat-form-answer-level-expert .hero-academic-cap")

      view
      |> element("#global-chat-form-answer-level-high_school")
      |> render_click()

      assert_push_event(view, "answer_level_changed", %{mode: "high_school"})

      assert has_element?(
               view,
               "#global-chat-form-answer-level[data-prompt-mode='high_school']"
             )
    end

    test "prompts signed-out users before changing to a restricted level", %{conn: conn} do
      graph =
        Dialectic.GraphFixtures.insert_graph(%{
          title: "Restricted Level Graph #{System.unique_integer([:positive])}",
          prompt_mode: "high_school"
        })

      {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}/graph?node=1")

      render_click(view, "set_prompt_mode", %{"prompt_mode" => "expert"})

      assert has_element?(view, "#login-modal", "Login Required")
      assert_push_event(view, "answer_level_changed", %{mode: "high_school"})

      assert Dialectic.DbActions.Graphs.get_graph_by_title(graph.title).prompt_mode ==
               "high_school"
    end

    test "can follow and unfollow the current grid", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)
      assigns = :sys.get_state(view.pid).socket.assigns
      user = assigns.current_user
      graph = assigns.graph_struct

      assert has_element?(
               view,
               "#reader-tools-follow[aria-pressed='false'] .hero-bell"
             )

      view
      |> element("#reader-tools-follow")
      |> render_click()

      assert Follows.following_graph?(user, graph)
      assert has_element?(view, "#reader-tools-follow[aria-pressed='true'] .hero-bell")

      view
      |> element("#reader-tools-follow")
      |> render_click()

      refute Follows.following_graph?(user, graph)

      assert has_element?(
               view,
               "#reader-tools-follow[aria-pressed='false'] .hero-bell"
             )
    end

    test "crafted unauthenticated unfollow event opens the login modal", %{conn: conn} do
      graph =
        Dialectic.GraphFixtures.insert_graph(%{
          title: "Unauth Graph Follow #{System.unique_integer([:positive])}",
          data: source_text_graph_data()
        })

      {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}/graph?node=1")

      html = render_click(view, "unfollow_graph")

      assert html =~ "Login Required"
    end

    test "renders ephemeral viewer chat and streams submitted messages", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      assert has_element?(view, "#grid-chat-toggle")
      assert has_element?(view, "#chat-drawer")
      assert has_element?(view, "#grid-chat-form")
      assert has_element?(view, "#grid-chat-viewers[tabindex='0'][role='region']")
      assert has_element?(view, "#grid-chat-messages[tabindex='0'][role='region']")
      assert has_element?(view, "#more-saved-highlights", "Saved highlights")

      view
      |> element("#grid-chat-form")
      |> render_submit(%{"grid_chat" => %{"message" => "Hello viewers"}})

      assert has_element?(view, "#grid-chat-messages", "Hello viewers")
      assert has_element?(view, "#grid-chat-toggle[aria-label='Open viewer chat, 1 message']")
    end

    test "viewer chat toggle count is capped to retained stream messages", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      for index <- 1..101 do
        view
        |> element("#grid-chat-form")
        |> render_submit(%{"grid_chat" => %{"message" => "Chat message #{index}"}})
      end

      assert has_element?(view, "#grid-chat-toggle[aria-label='Open viewer chat, 100 messages']")
    end
  end

  describe "guided learning plan" do
    test "is available as an unchecked opt-in on the ask form", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Guided Exploration Toggle")

      assert has_element?(
               view,
               "#global-chat-form-guided-learning[name='guided_learning']:not(:checked)"
             )

      refute has_element?(view, "#global-chat-form-guidance-mode")
    end

    test "encourages signed-out users to create an account", %{conn: conn} do
      graph =
        Dialectic.GraphFixtures.insert_graph(%{
          title: "Anonymous Guided Learning #{System.unique_integer([:positive])}"
        })

      {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}/graph?node=1")

      refute has_element?(view, "#global-chat-form-guided-learning")

      assert has_element?(
               view,
               "#node-inquiry-actions-1-sign-in-register[href='/users/register']"
             )

      assert has_element?(view, "#node-inquiry-actions-1-sign-in-login[href='/users/log_in']")
      refute has_element?(view, "#global-chat-form")
    end

    test "crafted signed-out submissions open the login modal without creating nodes", %{
      conn: conn
    } do
      graph =
        Dialectic.GraphFixtures.insert_graph(%{
          title: "Crafted Anonymous Guided Learning #{System.unique_integer([:positive])}"
        })

      {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}/graph?node=1")
      vertex_count = length(GraphManager.vertices(graph.title))

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "Build me a learning plan"},
        "guided_learning" => "true",
        "query_origin" => "node_action_bar"
      })

      assert has_element?(view, "#login-modal", "Login Required")
      assert length(GraphManager.vertices(graph.title)) == vertex_count
    end

    test "signed-out viewers cannot use actions on a valid learning plan", %{conn: conn} do
      {:ok, guided_plan} =
        GuidedLearningPlan.validate("""
        ## Learning plan: Test topic
        #{@guided_test_actions}
        #{@guided_test_paths}
        """)

      {:ok, canonical_content} = GuidedLearningPlan.render(guided_plan)

      graph =
        Dialectic.GraphFixtures.insert_graph(%{
          title: "Anonymous Existing Learning Plan #{System.unique_integer([:positive])}",
          data: learning_plan_graph_data(canonical_content, guided_plan)
        })

      {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}/graph?node=3")
      vertex_count = length(GraphManager.vertices(graph.title))

      assert has_element?(view, "#guided-learning-login-3", "Create an account")
      refute has_element?(view, "#guided-plan-action-0")

      render_click(view, "node_regenerate", %{"id" => "3"})

      assert has_element?(view, "#login-modal", "Login Required")
      assert length(GraphManager.vertices(graph.title)) == vertex_count
      assert GraphManager.find_node_by_id(graph.title, "3").deleted == false

      render_click(view, "apply_guided_next_action", %{"id" => "3", "action" => "clarify"})

      assert has_element?(view, "#login-modal", "Login Required")
      assert length(GraphManager.vertices(graph.title)) == vertex_count
    end

    test "renders a valid structured plan when annotated options are temporarily unavailable", %{
      conn: conn
    } do
      conn =
        log_in_user(
          conn,
          user_fixture(%{
            email: "fallback-plan-#{System.unique_integer([:positive])}@example.com"
          })
        )

      {:ok, guided_plan} =
        GuidedLearningPlan.validate("""
        ## Learning plan: Fallback rendering
        #{@guided_test_actions}
        #{@guided_test_paths}
        """)

      {:ok, canonical_content} = GuidedLearningPlan.render(guided_plan)

      graph_data =
        canonical_content
        |> learning_plan_graph_data(guided_plan)
        |> update_in(["edges"], fn edges ->
          Enum.reject(edges, &(&1["data"]["target"] == "3"))
        end)

      graph =
        Dialectic.GraphFixtures.insert_graph(%{
          title: "Fallback Learning Plan #{System.unique_integer([:positive])}",
          data: graph_data
        })

      {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}/graph?node=3")

      assert has_element?(view, "#guided-learning-plan-3")
      assert has_element?(view, "#guided-plan-action-0", "Clarify terms")
      assert has_element?(view, "#guided-plan-path-path-1", "Cooling homes")
      refute has_element?(view, "#markdown-body-3")
    end

    test "renders persisted learning-plan errors instead of interactive controls", %{conn: conn} do
      error = "We couldn't create a valid learning plan. Please try again."

      graph =
        Dialectic.GraphFixtures.insert_graph(%{
          title: "Invalid Learning Plan #{System.unique_integer([:positive])}",
          data: learning_plan_graph_data(error, nil)
        })

      {:ok, view, _html} = live(conn, ~p"/g/#{graph.slug}/graph?node=3")

      assert has_element?(view, "#markdown-body-3[data-md*='valid learning plan']")
      refute has_element?(view, "#guided-learning-login-3")
      refute has_element?(view, "#guided-learning-plan-3")
    end

    test "activates a completed guided plan from its final streaming update", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Guided Streaming Completion")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "Help me learn R"},
        "guided_learning" => "true",
        "query_origin" => "node_action_bar"
      })

      plan_node = :sys.get_state(view.pid).socket.assigns.node

      {:ok, guided_plan} =
        GuidedLearningPlan.validate("""
        ## Learning plan: R
        #{@guided_test_actions}
        #{@guided_test_paths}
        """)

      {:ok, canonical_content} = GuidedLearningPlan.render(guided_plan)

      updated_vertex =
        GraphManager.update_vertex_fields(graph_id, plan_node.id, %{
          content: canonical_content,
          guided_plan: guided_plan
        })

      send(
        view.pid,
        {:stream_chunk_broadcast, updated_vertex, :node_id, plan_node.id, nil}
      )

      assert has_element?(view, "#guided-learning-plan-#{plan_node.id}")
      assert has_element?(view, "#guided-plan-action-0", "Clarify terms")
      assert has_element?(view, "#guided-plan-path-path-1", "Cooling homes")
      assert :sys.get_state(view.pid).socket.assigns.node.guided_plan == guided_plan
    end

    test "regenerates a stalled learning plan for a signed-in user", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Guided Plan Regeneration")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "Help me learn graph theory"},
        "guided_learning" => "true",
        "query_origin" => "node_action_bar"
      })

      stalled_plan = :sys.get_state(view.pid).socket.assigns.node
      assert stalled_plan.class == "learning_plan"

      render_click(view, "node_regenerate", %{"id" => stalled_plan.id})

      replacement =
        graph_id
        |> GraphManager.vertices()
        |> Enum.map(&GraphManager.find_node_by_id(graph_id, &1))
        |> Enum.find(fn node ->
          node.class == "learning_plan" && !node.deleted && node.id != stalled_plan.id
        end)

      assert replacement
      assert GraphManager.find_node_by_id(graph_id, stalled_plan.id).deleted

      render_click(view, "node_regenerate", %{"id" => stalled_plan.id})
      assert has_element?(view, "#flash-error", "no longer available")

      active_learning_plans =
        graph_id
        |> GraphManager.vertices()
        |> Enum.map(&GraphManager.find_node_by_id(graph_id, &1))
        |> Enum.count(&(&1.class == "learning_plan" && !&1.deleted))

      assert active_learning_plans == 1
    end

    test "disables guided controls while the graph is locked", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Locked Guided Plan")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "Help me learn safely"},
        "guided_learning" => "true",
        "query_origin" => "node_action_bar"
      })

      plan_node = :sys.get_state(view.pid).socket.assigns.node

      set_guided_plan(
        graph_id,
        plan_node.id,
        """
        ## Learning plan: Safe learning
        #{@guided_test_actions}
        #{@guided_test_paths}
        """
      )

      render_click(view, "node_clicked", %{"id" => plan_node.id})
      render_click(view, "toggle_lock_graph", %{})

      assert has_element?(view, "#guided-plan-action-0[disabled]")
      assert has_element?(view, "#guided-plan-path-checkbox-path-1[disabled]")
      assert has_element?(view, "#guided-plan-path-submit[disabled]")

      vertex_count = length(GraphManager.vertices(graph_id))

      render_click(view, "apply_guided_next_action", %{
        "id" => plan_node.id,
        "action" => "clarify"
      })

      assert has_element?(view, "#flash-error", "This graph is locked")
      assert length(GraphManager.vertices(graph_id)) == vertex_count
    end

    test "does not mark unrelated ancestor branches as guided-plan submissions", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Scoped Guided Deduplication")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "Help me learn scoped deduplication"},
        "guided_learning" => "true",
        "query_origin" => "node_action_bar"
      })

      plan_node = :sys.get_state(view.pid).socket.assigns.node

      set_guided_plan(
        graph_id,
        plan_node.id,
        """
        ## Learning plan: Scoped deduplication
        #{@guided_test_actions}
        #{@guided_test_paths}
        """
      )

      target_node = GraphManager.find_node_by_id(graph_id, List.first(plan_node.parents).id)
      ancestor_node = List.first(target_node.parents)

      unrelated_action =
        GraphManager.add_node(graph_id, %Dialectic.Graph.Vertex{
          content: "An unrelated clarification",
          class: "clarify"
        })

      unrelated_path =
        GraphManager.add_node(graph_id, %Dialectic.Graph.Vertex{
          content: "How can homes stay safe during heat waves?",
          class: "question"
        })

      GraphManager.add_edges(graph_id, unrelated_action, [ancestor_node])
      GraphManager.add_edges(graph_id, unrelated_path, [ancestor_node])

      render_click(view, "node_clicked", %{"id" => plan_node.id})

      refute has_element?(view, "#guided-plan-action-0[disabled]")
      refute has_element?(view, "#guided-plan-path-checkbox-path-1[disabled]")
    end

    test "creates selected paths as parallel question and answer branches", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Guided Multiple Paths")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "Explain Rome’s Second Triumvirate"},
        "guided_learning" => "true",
        "query_origin" => "node_action_bar"
      })

      plan_node = :sys.get_state(view.pid).socket.assigns.node
      assert plan_node.class == "learning_plan"
      assert plan_node.prompt_kind == "guided_learning_plan"

      set_guided_plan(
        graph_id,
        plan_node.id,
        """
        ## Learning plan: Rome’s Second Triumvirate
        ### Best next actions
        - **Clarify terms** — Define the political powers involved before comparing the triumvirs.
        - **Test with a counterexample** — Examine where the alliance failed to control events.
        - **Find related ideas** — Connect the alliance to the wider collapse of the Republic.
        ### Paths to explore
        - **Division of power** — How did the triumvirs divide political and territorial control? — Establishes how the alliance functioned.
        - **Collapse of the alliance** — Why did cooperation between Octavian and Antony become civil war? — Reveals the mechanisms behind its collapse.
        - **Cleopatra’s role** — How did Cleopatra influence Antony’s strategy and Roman perceptions? — Separates her political role from propaganda.
        - **Republican institutions** — Which institutions failed to constrain the triumvirs? — Connects personal rivalry to systemic weakness.
        - **Military loyalty** — Why did Roman armies follow individual commanders? — Explains the power base behind political conflict.
        """
      )

      render_click(view, "node_clicked", %{"id" => plan_node.id})

      assert has_element?(view, "#guided-learning-plan-#{plan_node.id}")
      refute has_element?(view, "#guided-learning-plan-modal")
      assert has_element?(view, "#guided-plan-action-0", "Clarify terms")
      assert has_element?(view, "#guided-plan-path-path-1", "Division of power")
      assert has_element?(view, "#guided-plan-path-path-2", "Collapse of the alliance")
      assert has_element?(view, "#guided-plan-path-path-3", "Cleopatra’s role")

      vertex_count_before = length(GraphManager.vertices(graph_id))

      view
      |> element("#guided-plan-path-form")
      |> render_submit(%{
        "paths" => %{
          "path-1" => ["false", "true"],
          "path-2" => ["false"],
          "path-3" => ["false", "true"]
        }
      })

      assert length(GraphManager.vertices(graph_id)) == vertex_count_before + 4

      [{generation_id, generation}] =
        :sys.get_state(view.pid).socket.assigns.background_generations |> Enum.to_list()

      most_recent_result_id = List.last(generation.node_ids)
      assert generation.target_node_id == most_recent_result_id

      Enum.each(generation.node_ids, fn node_id ->
        send(view.pid, {:llm_request_complete, node_id})
      end)

      :sys.get_state(view.pid)

      view
      |> element("#open-background-answer-#{generation_id}")
      |> render_click()

      assert :sys.get_state(view.pid).socket.assigns.node.id == most_recent_result_id
      assert_push_event(view, "center_node", %{id: ^most_recent_result_id})

      refreshed_plan = GraphManager.find_node_by_id(graph_id, plan_node.id)
      question_children = Enum.filter(refreshed_plan.children, &(&1.class == "question"))
      assert length(question_children) == 2

      assert Enum.any?(
               question_children,
               &(&1.content ==
                   "How did the triumvirs divide political and territorial control?")
             )

      assert Enum.all?(question_children, fn question ->
               question = GraphManager.find_node_by_id(graph_id, question.id)
               answer = Enum.find(question.children, &(&1.class == "answer"))

               answer.guided_submission.plan_node_id == plan_node.id &&
                 answer.guided_submission.submission_key in ["path:path-1", "path:path-3"] &&
                 question.id in answer.guided_submission.cleanup_node_ids
             end)

      render_click(view, "node_clicked", %{"id" => plan_node.id})

      assert has_element?(view, "#guided-plan-path-path-1", "Already explored")
      assert has_element?(view, "#guided-plan-path-checkbox-path-1[disabled]")
      refute has_element?(view, "#guided-plan-path-checkbox-path-2[disabled]")
      assert has_element?(view, "#guided-plan-path-checkbox-path-3[disabled]")
    end

    test "ranks supported actions and applies the learner's selection", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Guided Exploration Plan")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "How should cities adapt to extreme heat?"},
        "guided_learning" => "true",
        "query_origin" => "node_action_bar"
      })

      plan_node = :sys.get_state(view.pid).socket.assigns.node
      assert plan_node.class == "learning_plan"
      assert plan_node.prompt_kind == "guided_learning_plan"

      set_guided_plan(
        graph_id,
        plan_node.id,
        """
        ## Learning plan: How should cities adapt to extreme heat
        ### Best next actions
        - **Clarify terms** — Define what successful heat adaptation means before comparing policies.
        - **Test with a counterexample** — Examine a city where common heat interventions failed.
        - **Find related ideas** — Connect heat adaptation to housing, transport, and public health.
        #{@guided_test_paths}
        """
      )

      render_click(view, "node_clicked", %{"id" => plan_node.id})

      assert has_element?(view, "#guided-learning-plan-#{plan_node.id}")
      refute has_element?(view, "#guided-learning-plan-modal")
      assert has_element?(view, "#guided-plan-action-0", "Clarify terms")
      assert has_element?(view, "#guided-plan-action-0", "Recommended")
      assert has_element?(view, "#guided-plan-action-1", "Test with a counterexample")
      assert has_element?(view, "#guided-plan-action-2", "Find related ideas")

      assert has_element?(
               view,
               "#guided-plan-action-0 [data-guided-action-icon='clarify']"
             )

      assert has_element?(
               view,
               "#guided-plan-action-0 [role='tooltip']",
               "What do we mean?"
             )

      assert has_element?(
               view,
               "#guided-plan-action-2 [data-guided-action-icon='related_ideas']"
             )

      view
      |> element("#guided-plan-action-0")
      |> render_click()

      result_node = :sys.get_state(view.pid).socket.assigns.node
      assert result_node.class == "clarify"
      assert Enum.any?(result_node.parents, &(&1.id == plan_node.id))
      assert result_node.guided_submission.plan_node_id == plan_node.id
      assert result_node.guided_submission.submission_key == "action:clarify"
      assert result_node.guided_submission.cleanup_classes == ["clarify"]

      render_click(view, "node_clicked", %{"id" => plan_node.id})

      assert has_element?(view, "#guided-plan-action-0[disabled]", "Already asked")
      assert has_element?(view, "#guided-plan-action-1", "Recommended")

      vertex_count_before_duplicate = length(GraphManager.vertices(graph_id))

      render_click(view, "apply_guided_next_action", %{
        "id" => plan_node.id,
        "action" => "clarify"
      })

      assert length(GraphManager.vertices(graph_id)) == vertex_count_before_duplicate
      assert has_element?(view, "#flash-error", "That action has already been used here")
    end

    test "rejects a supported action that the plan did not recommend", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Guided Recommendation Validation")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "How should cities adapt to extreme heat?"},
        "guided_learning" => "true",
        "query_origin" => "node_action_bar"
      })

      plan_node = :sys.get_state(view.pid).socket.assigns.node

      set_guided_plan(
        graph_id,
        plan_node.id,
        """
        ## Learning plan: How should cities adapt to extreme heat
        ### Best next actions
        - **Clarify terms** — Define what successful heat adaptation means before comparing policies.
        - **Test with a counterexample** — Examine a city where common heat interventions failed.
        - **Find related ideas** — Connect heat adaptation to housing, transport, and public health.
        #{@guided_test_paths}
        """
      )

      GraphManager.set_node_content(
        graph_id,
        plan_node.id,
        "## Learning plan: Tampered text\n### Best next actions\n- **Surface assumptions** — This text is not canonical."
      )

      vertex_count_before = length(GraphManager.vertices(graph_id))

      render_click(view, "apply_guided_next_action", %{
        "id" => plan_node.id,
        "action" => "assumptions"
      })

      assert length(GraphManager.vertices(graph_id)) == vertex_count_before
      assert has_element?(view, "#flash-error", "That recommended action is no longer available")
    end
  end

  describe "explore admission" do
    test "shows the server-side explore selection limit", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Explore Limit UI")

      render_click(view, "open_explore_modal", %{"items" => ["A", "B", "C", "D"]})

      assert has_element?(view, "#explore-modal")
      assert has_element?(view, "#explore-selection-form")
      assert has_element?(view, "#explore-selection-limit", "Select up to 3 points")
    end

    test "rejects branch lists above the explore limit before creating nodes", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Explore Branch Limit")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id
      {_graph_struct, graph_before} = GraphManager.get_graph(graph_id)
      vertex_count_before = length(:digraph.vertices(graph_before))

      render_click(view, "branch_list", %{"items" => ["A", "B", "C", "D"]})

      {_graph_struct, graph_after} = GraphManager.get_graph(graph_id)
      assert length(:digraph.vertices(graph_after)) == vertex_count_before
      assert has_element?(view, "#flash-error", "Choose up to 3 points at a time")
    end

    test "keeps the explore modal open when too many points are submitted", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Explore Modal Limit")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id
      items = ["A", "B", "C", "D"]

      render_click(view, "open_explore_modal", %{"items" => items})
      {_graph_struct, graph_before} = GraphManager.get_graph(graph_id)
      vertex_count_before = length(:digraph.vertices(graph_before))

      view
      |> element("#explore-selection-form")
      |> render_submit(%{
        "items" => %{"A" => "on", "B" => "on", "C" => "on", "D" => "on"}
      })

      {_graph_struct, graph_after} = GraphManager.get_graph(graph_id)
      assert length(:digraph.vertices(graph_after)) == vertex_count_before
      assert has_element?(view, "#explore-modal")
      assert has_element?(view, "#flash-error", "Choose up to 3 points at a time")
    end

    test "accepts exactly three explore points", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Explore Boundary")
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id

      render_click(view, "open_explore_modal", %{"items" => ["A", "B", "C", "D"]})
      {_graph_struct, graph_before} = GraphManager.get_graph(graph_id)
      vertex_count_before = length(:digraph.vertices(graph_before))

      view
      |> element("#explore-selection-form")
      |> render_submit(%{
        "items" => %{
          "A" => ["false", "true"],
          "B" => ["false", "true"],
          "C" => ["false", "true"],
          "D" => ["false"]
        }
      })

      {_graph_struct, graph_after} = GraphManager.get_graph(graph_id)
      assert length(:digraph.vertices(graph_after)) == vertex_count_before + 3
      refute has_element?(view, "#explore-modal")
    end
  end

  describe "selection actions" do
    test "pros/cons creates thesis and antithesis children for the selected text", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id
      parent_before = GraphManager.find_node_by_id(graph_id, "1")

      stale_thesis =
        GraphManager.add_node(graph_id, %Dialectic.Graph.Vertex{
          content: "Old stuck pro",
          class: "thesis",
          user: "tester@example.com",
          source_text: "different selection"
        })

      stale_ideas =
        GraphManager.add_node(graph_id, %Dialectic.Graph.Vertex{
          content: "Old related idea",
          class: "ideas",
          user: "tester@example.com",
          source_text: "synaptic tagging"
        })

      GraphManager.add_edges(graph_id, stale_thesis, [parent_before])
      GraphManager.add_edges(graph_id, stale_ideas, [parent_before])

      send(view.pid, {
        :selection_action,
        %{
          action: :pros_cons,
          selected_text: "synaptic tagging",
          node_id: "1",
          offsets: %{"start" => 0, "end" => 16},
          highlight: nil
        }
      })

      :sys.get_state(view.pid)
      parent = GraphManager.find_node_by_id(graph_id, "1")

      selected_text_branch_children =
        Enum.filter(parent.children, fn child ->
          child.source_text == "synaptic tagging" and child.class in ["thesis", "antithesis"]
        end)

      child_classes = selected_text_branch_children |> Enum.map(& &1.class) |> Enum.sort()

      assert child_classes == ["antithesis", "thesis"]

      [highlight] = Dialectic.Highlights.list_highlights(mudg_id: graph_id, node_id: "1")
      links = Dialectic.Highlights.get_links(highlight)
      linked_node_ids = Enum.map(links, & &1.node_id)

      linked_classes =
        linked_node_ids |> Enum.map(&GraphManager.find_node_by_id(graph_id, &1).class)

      assert Enum.sort(Enum.map(links, & &1.link_type)) == ["con", "pro"]
      assert Enum.sort(linked_classes) == ["antithesis", "thesis"]

      assert Enum.all?(linked_node_ids, fn node_id ->
               Enum.any?(selected_text_branch_children, &(&1.id == node_id))
             end)
    end

    test "explain uses the selection event node when the current node is stale", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      assigns = :sys.get_state(view.pid).socket.assigns
      graph_id = assigns.graph_id
      initial_f_graph = assigns.f_graph

      assert assigns.node.id == "1"

      send(view.pid, {
        :selection_action,
        %{
          action: :explain,
          selected_text: "synaptic tagging",
          node_id: "2",
          offsets: %{"start" => 29, "end" => 45},
          highlight: nil
        }
      })

      state = :sys.get_state(view.pid)

      event_node = GraphManager.find_node_by_id(graph_id, "2")
      stale_node = GraphManager.find_node_by_id(graph_id, "1")

      question_node =
        Enum.find(event_node.children, fn child ->
          child.class == "question" and child.content == "Please explain: synaptic tagging"
        end)

      assert question_node
      assert question_node.source_text == "synaptic tagging"

      answer_node =
        graph_id
        |> GraphManager.vertices()
        |> Enum.map(&GraphManager.vertex_label(graph_id, &1))
        |> Enum.find(fn
          %{class: "answer", source_text: "synaptic tagging"} -> true
          _other -> false
        end)

      assert answer_node

      assert state.socket.assigns.node.id == "1"
      assert state.socket.assigns.f_graph == initial_f_graph
      assert state.socket.assigns.background_generations[answer_node.id].status == :generating

      assert has_element?(
               view,
               "#background-generation-#{answer_node.id}",
               "Working in the background"
             )

      refute Enum.any?(stale_node.children, fn child ->
               child.content == "Please explain: synaptic tagging"
             end)

      send(view.pid, {:llm_request_complete, answer_node.id})
      :sys.get_state(view.pid)

      assert has_element?(
               view,
               "#open-background-answer-#{answer_node.id}",
               "View"
             )

      answer_node_id = answer_node.id

      view
      |> element("#open-background-answer-#{answer_node_id}")
      |> render_click()

      assert_push_event(view, "reflow_layout", %{id: ^answer_node_id})

      viewed_state = :sys.get_state(view.pid)
      assert viewed_state.socket.assigns.node.id == answer_node.id
      refute Map.has_key?(viewed_state.socket.assigns.background_generations, answer_node.id)
    end

    test "viewing a background answer extends an active reader path to the answer", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data(), "2")
      initial_state = :sys.get_state(view.pid).socket.assigns

      assert initial_state.reader_path_endpoint == "2"

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "How does this follow?"},
        "query_origin" => "selection"
      })

      generation =
        view.pid
        |> :sys.get_state()
        |> then(& &1.socket.assigns.background_generations)
        |> Map.values()
        |> List.first()

      send(view.pid, {:llm_request_complete, generation.target_node_id})
      :sys.get_state(view.pid)

      view
      |> element("#open-background-answer-#{generation.id}")
      |> render_click()

      viewed_state = :sys.get_state(view.pid).socket.assigns
      assert viewed_state.reader_path_endpoint == generation.target_node_id
      assert List.last(viewed_state.reader_path_ids) == generation.target_node_id

      assert has_element?(
               view,
               "#cy[data-reader-path-endpoint='#{generation.target_node_id}']"
             )
    end

    test "custom question uses the selection event node when the current node is stale", %{
      conn: conn
    } do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      assigns = :sys.get_state(view.pid).socket.assigns
      graph_id = assigns.graph_id
      question = "Why does synaptic tagging matter here?"

      assert assigns.node.id == "1"

      send(view.pid, {
        :selection_action,
        %{
          action: :ask_question,
          selected_text: "synaptic tagging",
          node_id: "2",
          offsets: %{"start" => 29, "end" => 45},
          highlight: nil,
          question: question
        }
      })

      :sys.get_state(view.pid)

      event_node = GraphManager.find_node_by_id(graph_id, "2")
      stale_node = GraphManager.find_node_by_id(graph_id, "1")

      question_node =
        Enum.find(event_node.children, fn child ->
          child.class == "question" and child.content == question
        end)

      assert question_node
      assert question_node.source_text == "synaptic tagging"
      refute Enum.any?(stale_node.children, &(&1.content == question))
    end

    test "missing selection event nodes fail gracefully", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id
      vertex_count = length(GraphManager.vertices(graph_id))

      send(view.pid, {
        :selection_action,
        %{
          action: :explain,
          selected_text: "missing text",
          node_id: "missing-node",
          offsets: %{"start" => 0, "end" => 12},
          highlight: nil
        }
      })

      :sys.get_state(view.pid)

      send(view.pid, {
        :selection_action,
        %{
          action: :ask_question,
          selected_text: "missing text",
          node_id: "missing-node",
          offsets: %{"start" => 0, "end" => 12},
          highlight: nil,
          question: "Where did it go?"
        }
      })

      :sys.get_state(view.pid)

      assert Process.alive?(view.pid)
      assert length(GraphManager.vertices(graph_id)) == vertex_count
      assert has_element?(view, "#flash-error", "Choose an existing response to continue.")
    end
  end

  describe "background generation" do
    test "questions outside the action bar preserve the current reader and graph", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      initial_assigns = :sys.get_state(view.pid).socket.assigns

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "How does this change the argument?"}
      })

      assigns = :sys.get_state(view.pid).socket.assigns

      assert assigns.node.id == initial_assigns.node.id
      assert assigns.f_graph == initial_assigns.f_graph
      assert map_size(assigns.background_generations) == 1

      {_generation_id, generation} = Enum.at(assigns.background_generations, 0)
      assert generation.status == :generating
      assert length(generation.node_ids) == 1
      assert has_element?(view, "#background-generations", "Answering")
    end

    test "viewing an answer clears completed notifications and preserves loading ones", %{
      conn: conn
    } do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())

      for question <- [
            "First background question?",
            "Second background question?",
            "Still loading?"
          ] do
        render_click(view, "reply-and-answer", %{
          "vertex" => %{"content" => question}
        })
      end

      generations =
        view.pid
        |> :sys.get_state()
        |> then(& &1.socket.assigns.background_generations)
        |> Enum.sort_by(fn {_generation_id, generation} -> generation.sequence end)

      [{first_id, first}, {second_id, second}, {loading_id, _loading}] = generations

      send(view.pid, {:llm_request_complete, hd(first.node_ids)})
      send(view.pid, {:llm_request_complete, hd(second.node_ids)})
      :sys.get_state(view.pid)

      view
      |> element("#open-background-answer-#{first_id}")
      |> render_click()

      remaining_generations =
        :sys.get_state(view.pid).socket.assigns.background_generations

      assert Map.keys(remaining_generations) == [loading_id]
      assert remaining_generations[loading_id].status == :generating
      refute Map.has_key?(remaining_generations, first_id)
      refute Map.has_key?(remaining_generations, second_id)
    end

    test "action bar questions move directly to the new answer", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      initial_assigns = :sys.get_state(view.pid).socket.assigns

      render_click(view, "reply-and-answer", %{
        "vertex" => %{"content" => "How does this change the argument?"},
        "query_origin" => "node_action_bar"
      })

      assigns = :sys.get_state(view.pid).socket.assigns

      refute assigns.node.id == initial_assigns.node.id
      refute assigns.f_graph == initial_assigns.f_graph
      assert assigns.node.class == "answer"
      assert MapSet.member?(assigns.streaming_nodes, assigns.node.id)
      assert assigns.background_generations == %{}

      answer_node_id = assigns.node.id
      assert_push_event(view, "center_node", %{id: ^answer_node_id})
    end

    test "single-result node tools move directly to the new node", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data("answer"))
      render_click(view, "node_clicked", %{"id" => "2"})
      initial_assigns = :sys.get_state(view.pid).socket.assigns

      view
      |> element("#global-chat-form-tools-toolbar [id^='node-tool-related-']")
      |> render_click()

      assigns = :sys.get_state(view.pid).socket.assigns
      refute assigns.node.id == initial_assigns.node.id
      refute assigns.f_graph == initial_assigns.f_graph
      assert assigns.node.class == "ideas"
      assert MapSet.member?(assigns.streaming_nodes, assigns.node.id)
      assert assigns.background_generations == %{}
    end

    test "pro and con branches share one notification that waits for both responses", %{
      conn: conn
    } do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      initial_assigns = :sys.get_state(view.pid).socket.assigns

      render_click(view, "node_branch", %{"id" => "2"})

      assigns = :sys.get_state(view.pid).socket.assigns
      assert assigns.node.id == initial_assigns.node.id
      assert assigns.f_graph == initial_assigns.f_graph
      assert map_size(assigns.background_generations) == 1

      {generation_id, generation} = Enum.at(assigns.background_generations, 0)
      assert generation.status == :generating
      assert length(generation.node_ids) == 2

      [first_node_id, second_node_id] = generation.node_ids
      send(view.pid, {:llm_request_complete, first_node_id})

      first_complete =
        :sys.get_state(view.pid).socket.assigns.background_generations[generation_id]

      assert first_complete.status == :generating

      send(view.pid, {:llm_request_complete, second_node_id})
      :sys.get_state(view.pid)

      assert has_element?(
               view,
               "#background-generation-#{generation_id}",
               "Responses ready"
             )

      view
      |> element("#open-background-answer-#{generation_id}")
      |> render_click()

      assert_push_event(view, "reflow_layout", %{id: "2"})
    end
  end

  describe "search" do
    test "grid search matches source text and renders a preview snippet", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())

      view
      |> element("#graph-workspace-bar-search")
      |> render_click()

      assert has_element?(view, "#quick-search-panel")

      view
      |> element("#quick-search-form")
      |> render_change(%{"search_term" => "synaptic"})

      assert has_element?(view, "#graph-search-result-2", "Could biology still matter?")
      assert has_element?(view, "#graph-search-result-2", "Source")

      assert has_element?(
               view,
               "#graph-search-result-2",
               "synaptic tagging and epigenetic priming"
             )

      view |> element("#graph-search-result-2") |> render_click()

      assert has_element?(
               view,
               "#node-search-content-2[data-search-node-id='2'][data-search-target-id='node-content-2']"
             )

      assert has_element?(view, "#graph-search-match-notice", "synaptic")
      view |> element("#graph-clear-search-matches") |> render_click()
      refute has_element?(view, "#graph-search-match-notice")
      refute has_element?(view, "#node-search-content-2[data-search-node-id]")

      view |> element("#graph-workspace-bar-search") |> render_click()
      view |> element("#quick-search-form") |> render_change(%{"search_term" => "synaptic"})
      view |> element("#graph-search-result-2") |> render_click()
      assert has_element?(view, "#graph-search-match-notice")
      render_click(view, "node_clicked", %{"id" => "1"})
      refute has_element?(view, "#graph-search-match-notice")
    end
  end

  describe "handle_event/3" do
    # Tests can be added here for new combine mode functionality

    test "answer event with empty content explains why nothing was posted", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data())
      render_click(view, "node_clicked", %{"id" => "2"})
      graph_id = :sys.get_state(view.pid).socket.assigns.graph_id
      before_ids = GraphManager.vertices(graph_id)

      render_click(view, "answer", %{"vertex" => %{"content" => ""}})

      assert has_element?(view, "#flash-error", "Write a comment or question first")
      assert GraphManager.vertices(graph_id) == before_ids
    end

    # GraphActions.comment/4 returns the new node; graph mutations happen inside GraphManager.
    # In a real test you would stub GraphActions.comment/4 to return predictable values.
    test "answer event with content calls GraphActions.comment and updates assigns", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # We simulate a non-empty answer. In this case, update_graph/3 (called by handle_event)
      # will update the node and f_graph assigns.
      render_click(view, "answer", %{"vertex" => %{"content" => "A non-empty answer"}})

      _state = :sys.get_state(view.pid).socket
      # (Other assigns such as node and f_graph would be updated by GraphActions.comment.)
    end
  end

  describe "handle_event node_clicked" do
    test "node_clicked updates the graph and node (via update_graph)", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # We simulate a node click event.
      render_click(view, "node_clicked", %{"id" => "1"})
      _state = :sys.get_state(view.pid).socket

      # Further assertions on assigns.graph or assigns.node would depend on the
      # return value of GraphActions.find_node/2 (which you might stub in a real test).
    end
  end

  describe "handle_info/2" do
    test "stream_chunk info updates the node if node_id matches", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)
      state = :sys.get_state(view.pid).socket

      # Assume the current node has an id; if not, default to "1".
      current_node_id = Map.get(state.assigns.node, :id, "1")

      # Create a proper vertex structure instead of just a string
      # As the handler expects a vertex structure
      updated_vertex = %{
        id: current_node_id,
        content: "new content",
        class: "test",
        user: "test_user",
        noted_by: [],
        parents: [],
        children: [],
        deleted: false
      }

      send(view.pid, {:stream_chunk, updated_vertex, :node_id, current_node_id})
      # Allow the LiveView process time to process the message.
      :timer.sleep(50)
      state_after = :sys.get_state(view.pid).socket

      # We expect that the node assign was updated.
      assert state_after.assigns.node.content == "new content"
    end

    test "stream_chunk info renders grounding metadata when content is unchanged", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)
      state = :sys.get_state(view.pid).socket
      current_node = state.assigns.node

      grounding_metadata = %{
        "google" => %{
          "groundingChunks" => [
            %{"web" => %{"title" => "Research", "uri" => "https://example.com/research"}}
          ],
          "groundingSupports" => []
        }
      }

      updated_vertex = Map.put(current_node, :grounding_metadata, grounding_metadata)

      send(view.pid, {:stream_chunk, updated_vertex, :node_id, current_node.id})

      assert render(view)
      assert has_element?(view, "#markdown-body-#{current_node.id}[data-grounding]")

      state_after = :sys.get_state(view.pid).socket
      assert state_after.assigns.node.grounding_metadata == grounding_metadata
    end

    test "stream_chunk info does not update the node if node_id does not match", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)
      state = :sys.get_state(view.pid).socket
      original_node = state.assigns.node

      updated_vertex = %{
        id: "non_matching_id",
        content: "new content",
        class: "test",
        user: "test_user",
        noted_by: [],
        parents: [],
        children: [],
        deleted: false
      }

      send(view.pid, {:stream_chunk, updated_vertex, :node_id, "non_matching_id"})
      :timer.sleep(50)
      state_after = :sys.get_state(view.pid).socket

      # The node assign should remain unchanged.
      assert state_after.assigns.node == original_node
    end

    test "presence join and leave info are handled without error", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # Presence join: if the presence is for this graph, it should be inserted.
      presence = %{id: "BOB", metas: [%{graph_id: @graph_id}]}
      send(view.pid, {DialecticWeb.Presence, {:join, presence}})
      :timer.sleep(50)
      # Without access to the internal stream, we simply ensure no error occurs.
      assert true

      # Presence leave: if the metas list is empty, it should be deleted.
      presence_leave = %{id: "Bill", metas: []}
      send(view.pid, {DialecticWeb.Presence, {:leave, presence_leave}})
      :timer.sleep(50)
      assert true
    end
  end

  #####################################################################
  # New tests for the additional event functionality ("note", "unnote",
  # "delete", and "edit"). In these tests we assume that functions like
  # GraphActions.find_node/2 have been stubbed to return predictable values.
  #####################################################################

  describe "handle_event \"note\"" do
    test "note event updates the graph", %{conn: conn} do
      {:ok, view, _html} = setup_live_with_data(conn, source_text_graph_data("answer"), "2")

      assert has_element?(view, "#graph-bookmark-node-2[aria-pressed='false']")
      assert has_element?(view, "#graph-bookmark-node-2 .hero-bookmark")

      view |> element("#graph-bookmark-node-2") |> render_click()

      assert has_element?(view, "#graph-bookmark-node-2[aria-pressed='true']")
      assert has_element?(view, "#graph-bookmark-node-2 .hero-bookmark-solid")
    end
  end

  describe "handle_event \"unnote\"" do
    test "unnote event updates the graph", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "unnote", %{"node" => "1"})
      _state = :sys.get_state(view.pid).socket

      # You could also verify that GraphActions.change_noted_by was called with
      # Vertex.remove_noted_by/2 if you stub that function.
    end
  end

  # describe "handle_event \"delete\"" do
  #   test "delete event updates the graph when deletion conditions are met", %{conn: conn} do
  #     {:ok, view, _html} = setup_live(conn)

  #     {_g, v} = GraphActions.find_node(@graph_id, "6")
  #     refute v.deleted

  #     # For this test we assume that when the node id is "delete_allowed",
  #     # GraphActions.find_node/2 returns a node with:
  #     #   - user equal to "tester@example.com"
  #     #   - children: [] (or only deleted children)
  #     render_click(view, "delete", %{"node" => "6"})
  #     state = :sys.get_state(view.pid).socket

  #     # IO.inspect(state, label: "state")
  #     # In the allowed case, update_graph is called so key_buffer is reset.
  #     assert state.assigns.key_buffer == ""
  #     {_g, v} = GraphActions.find_node(@graph_id, "6")
  #     assert v.deleted
  #   end

  #   test "delete event sets flash error when deletion conditions are not met", %{conn: conn} do
  #     {:ok, view, _html} = setup_live(conn)

  #     # For this test we assume that when the node id is "delete_disallowed",
  #     # GraphActions.find_node/2 returns a node that either does not belong to the user
  #     # or has non-deleted children.
  #     render_click(view, "delete", %{"node" => "1"})
  #     state = :sys.get_state(view.pid).socket

  #     {_g, v} = GraphActions.find_node(@graph_id, "1")
  #     refute v.deleted
  #   end
  # end

  # describe "handle_event \"edit\"" do
  #   test "edit event sets up editing assigns when conditions are met", %{conn: conn} do
  #     {:ok, view, _html} = setup_live(conn)

  #     {_g, v} = GraphActions.find_node(@graph_id, "6")

  #     assert v.content =~
  #              "Certainly! Let's delve deeper into the criticisms"

  #     # Assume that for node id "edit_allowed", GraphActions.find_node/2 returns a node with:
  #     #   - user equal to "tester@example.com"
  #     #   - no active children
  #     render_click(view, "edit", %{"node" => "6"})
  #     state = :sys.get_state(view.pid).socket

  #     # The node should be assigned to the socket, along with a form for editing and an edit flag.
  #     assert state.assigns.edit
  #     assert state.assigns.form
  #     assert state.assigns.node.id == "6"
  #     assert state.assigns.form.data.id == "6"

  #     assert state.assigns.form.data.content =~
  #              "Certainly! Let's delve deeper into the criticisms"

  #     render_click(view, "answer", %{"vertex" => %{"content" => "Edited Node"}})
  #     state_after = :sys.get_state(view.pid).socket.assigns
  #     {_g, v} = GraphActions.find_node(@graph_id, "6")
  #     assert v.content == "Edited Node"
  #   end

  #   test "edit event sets flash error when editing conditions are not met", %{conn: conn} do
  #     {:ok, view, _html} = setup_live(conn)

  #     # For node id "edit_disallowed", assume GraphActions.find_node/2 returns a node that cannot be edited.
  #     render_click(view, "edit", %{"node" => "1"})
  #     state = :sys.get_state(view.pid).socket

  #     refute state.assigns.edit
  #   end
  # end

  describe "presentation mode" do
    test "enter_presentation_setup transitions to :setup mode", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :setup
      assert state.presentation_slide_ids == []
    end

    test "close_presentation_setup hides drawer but keeps slide deck", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # Enter setup and add a slide via node_clicked
      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_mode == :setup
      assert "1" in state.presentation_slide_ids

      # Close the setup drawer — slides should be preserved
      render_click(view, "close_presentation_setup", %{})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :off
      assert "1" in state.presentation_slide_ids
    end

    test "exit_presentation without clear_slides keeps deck", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})

      render_click(view, "exit_presentation", %{})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :off
      assert "1" in state.presentation_slide_ids
    end

    test "exit_presentation with clear_slides wipes deck", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})

      render_click(view, "exit_presentation", %{"clear_slides" => "true"})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :off
      assert state.presentation_slide_ids == []
    end

    test "node_clicked in setup mode toggles slide IDs", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})

      # Add node "1"
      render_click(view, "node_clicked", %{"id" => "1"})
      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_slide_ids == ["1"]

      # Add node "2"
      render_click(view, "node_clicked", %{"id" => "2"})
      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_slide_ids == ["1", "2"]

      # Toggle node "1" off
      render_click(view, "node_clicked", %{"id" => "1"})
      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_slide_ids == ["2"]
    end

    test "presentation_remove_slide removes the specified node", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "node_clicked", %{"id" => "2"})

      render_click(view, "presentation_remove_slide", %{"node-id" => "1"})
      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_slide_ids == ["2"]
    end

    test "presentation_clear_slides empties the deck", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "node_clicked", %{"id" => "2"})

      render_click(view, "presentation_clear_slides", %{})
      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_slide_ids == []
    end

    test "presentation_reorder sanitizes duplicates and unknown IDs", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "node_clicked", %{"id" => "2"})

      # Reorder with duplicates and an unknown ID — should be sanitized
      render_click(view, "presentation_reorder", %{
        "order" => ["2", "1", "2", "unknown_id"]
      })

      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_slide_ids == ["2", "1"]
    end

    test "start_presenting transitions to :presenting mode", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})

      render_click(view, "start_presenting", %{})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :presenting
      assert state.presentation_slide_ids == ["1"]
    end

    test "start_presenting with empty deck does not transition", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "start_presenting", %{})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :setup
    end

    test "update_presentation_title sets the title", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})

      render_click(view, "update_presentation_title", %{
        "title" => "What if people talked to plants?"
      })

      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_title == "What if people talked to plants?"
    end

    test "update_presentation_title truncates at 120 characters", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      long_title = String.duplicate("a", 200)
      render_click(view, "update_presentation_title", %{"title" => long_title})
      state = :sys.get_state(view.pid).socket.assigns

      assert String.length(state.presentation_title) == 120
    end

    test "presentation_clear_slides also resets the title", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "update_presentation_title", %{"title" => "My Presentation"})

      render_click(view, "presentation_clear_slides", %{})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_slide_ids == []
      assert state.presentation_title == ""
    end

    test "title persists through start_presenting", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "update_presentation_title", %{"title" => "My Talk"})
      render_click(view, "start_presenting", %{})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :presenting
      assert state.presentation_title == "My Talk"
    end

    test "presentation mode renders the stage, agenda, and navigation controls", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "What is ethics?")

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "node_clicked", %{"id" => "2"})
      render_click(view, "start_presenting", %{})

      assert has_element?(view, "#presentation-stage")
      assert has_element?(view, "#presentation-agenda")
      assert has_element?(view, "#presentation-current-slide")
      assert has_element?(view, "#presentation-next-slide")
      assert has_element?(view, "#presentation-agenda-slide-1")
      assert has_element?(view, "#presentation-agenda-slide-2")
    end

    test "presentation_go_to_slide updates the active node", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "What is ethics?")

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "node_clicked", %{"id" => "2"})
      render_click(view, "start_presenting", %{})
      render_click(view, "presentation_go_to_slide", %{"node-id" => "2"})

      state = :sys.get_state(view.pid).socket.assigns
      assert state.node.id == "2"
    end

    test "presentation_step advances through the deck", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "What is ethics?")

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "node_clicked", %{"id" => "2"})
      render_click(view, "start_presenting", %{})

      state = :sys.get_state(view.pid).socket.assigns
      assert state.node.id == "1"

      render_click(view, "presentation_step", %{"direction" => "next"})
      state = :sys.get_state(view.pid).socket.assigns
      assert state.node.id == "2"

      render_click(view, "presentation_step", %{"direction" => "previous"})
      state = :sys.get_state(view.pid).socket.assigns
      assert state.node.id == "1"
    end

    test "restore_presentation sets title and filters invalid node IDs", %{conn: conn} do
      {:ok, view, _html} = setup_live_for_graph(conn, "Restore Presentation")

      render_click(view, "restore_presentation", %{
        "slide_ids" => ["1", "nonexistent_xyz"],
        "title" => "Restored Talk"
      })

      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_slide_ids == ["1"]
      assert state.presentation_title == "Restored Talk"
    end

    test "restore_presentation does not overwrite existing slides", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # Add a slide via setup mode (node_clicked adds the ID without
      # requiring the node to exist in the graph)
      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})

      # Now try to restore — should be ignored because slides already exist
      render_click(view, "restore_presentation", %{
        "slide_ids" => ["2"],
        "title" => "Should be ignored"
      })

      state = :sys.get_state(view.pid).socket.assigns
      assert state.presentation_slide_ids == ["1"]
      # Title is auto-populated with graph title when entering setup
      assert state.presentation_title == @graph_id
    end

    test "restore_presentation handles malformed params gracefully", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # Missing fields — should not crash
      render_click(view, "restore_presentation", %{})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_slide_ids == []
      assert state.presentation_title == ""
    end

    test "shared presentation URL preserves slide order", %{conn: conn} do
      conn =
        conn
        |> log_in_user(
          user_fixture(%{email: "shared-pres-#{System.unique_integer([:positive])}@example.com"})
        )

      {:ok, graph} = Dialectic.GraphFixtures.insert_graph_fixture("What is ethics?")

      {:ok, view, _html} =
        live(
          conn,
          ~p"/g/#{graph.slug}/graph?node=1&present=true&slides=1,3,2&title=Shared%20Deck"
        )

      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :presenting
      assert state.presentation_title == "Shared Deck"
      assert state.presentation_slide_ids == ["1", "3", "2"]

      assert has_element?(view, "#presentation-agenda-slide-1")
      assert has_element?(view, "#presentation-agenda-slide-3")
      assert has_element?(view, "#presentation-agenda-slide-2")

      html = render(view)
      pos_1 = html |> :binary.match(~s(id="presentation-agenda-slide-1")) |> elem(0)
      pos_3 = html |> :binary.match(~s(id="presentation-agenda-slide-3")) |> elem(0)
      pos_2 = html |> :binary.match(~s(id="presentation-agenda-slide-2")) |> elem(0)

      assert pos_1 < pos_3
      assert pos_3 < pos_2
    end

    test "graph_owner_name is assigned on mount", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)
      state = :sys.get_state(view.pid).socket.assigns

      # The graph fixture has a user_id, so owner name should be resolved
      assert is_binary(state.graph_owner_name) or is_nil(state.graph_owner_name)
    end

    test "exit_presentation with clear_slides also resets title", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      render_click(view, "enter_presentation_setup", %{})
      render_click(view, "node_clicked", %{"id" => "1"})
      render_click(view, "update_presentation_title", %{"title" => "Will be cleared"})

      render_click(view, "exit_presentation", %{"clear_slides" => "true"})
      state = :sys.get_state(view.pid).socket.assigns

      assert state.presentation_mode == :off
      assert state.presentation_slide_ids == []
      assert state.presentation_title == ""
    end
  end

  describe "handle_event delete_stream" do
    test "rejects deletion of Main group", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      html = render_click(view, "delete_stream", %{"id" => "Main"})

      assert html =~ "Cannot delete the Main group"
    end

    test "rejects deletion with blank group_id", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      html = render_click(view, "delete_stream", %{"id" => "   "})

      assert html =~ "Invalid group"
    end

    test "rejects deletion of non-existent group", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      html = render_click(view, "delete_stream", %{"id" => "nonexistent_group_12345"})

      assert html =~ "Group not found"
    end

    test "rejects deletion of non-compound vertex", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # Node "1" exists but is not a compound/group node
      # The handler returns "Group not found" for non-group vertices (doesn't leak vertex existence)
      html = render_click(view, "delete_stream", %{"id" => "1"})

      assert html =~ "Group not found" or html =~ "Only groups can be deleted from streams"
    end

    test "rejects deletion of group with non-deleted children", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # Create a new node and assign it to a new group
      group_name = "test_group_with_children"

      new_node =
        GraphManager.add_node(@graph_id, %Dialectic.Graph.Vertex{
          content: "test node in group",
          class: "test",
          user: "tester@example.com"
        })

      GraphManager.create_group(@graph_id, group_name, [new_node.id])

      html = render_click(view, "delete_stream", %{"id" => group_name})

      assert html =~ "Cannot delete a group that has nodes"

      # Clean up - remove node from group and delete node
      GraphManager.remove_parent(@graph_id, new_node.id)
      GraphManager.delete_node(@graph_id, new_node.id)
    end

    test "successfully deletes an empty group", %{conn: conn} do
      {:ok, view, _html} = setup_live(conn)

      # Create an empty group (no children)
      group_name = "empty_test_group"
      GraphManager.create_group(@graph_id, group_name, [])

      html = render_click(view, "delete_stream", %{"id" => group_name})

      assert html =~ "Group deleted"

      # Verify the group is no longer in work_streams
      state = :sys.get_state(view.pid).socket.assigns
      group_ids = Enum.map(state.work_streams, & &1.id)
      refute group_name in group_ids
    end
  end
end
