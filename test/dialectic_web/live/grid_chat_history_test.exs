defmodule DialecticWeb.GridChatHistoryTest do
  use DialecticWeb.ConnCase, async: false

  import Dialectic.GraphFixtures
  import Phoenix.LiveViewTest

  alias DialecticWeb.GridChat

  test "reader and grid viewers share a chat room and browser storage key", %{conn: conn} do
    graph = insert_graph(%{title: "Reader and grid chat"})
    {:ok, grid, _} = live(conn, ~p"/g/#{graph.slug}/graph")
    {:ok, reader, _} = live(conn, ~p"/g/#{graph.slug}")

    assert has_element?(reader, "#reader-top-menu #grid-chat-toggle[aria-controls='chat-drawer']")
    assert has_element?(reader, "#grid-chat-viewer-count", "2 viewers")

    storage_key = GridChat.storage_key(graph.title, nil)

    for view <- [reader, grid] do
      assert has_element?(view, "#grid-chat-history-status[data-storage-key='#{storage_key}']")
    end

    for {sender, recipient, body} <- [
          {reader, grid, "Hello from the reader"},
          {grid, reader, "Hello from the grid"}
        ] do
      sender
      |> element("#grid-chat-form")
      |> render_submit(%{"grid_chat" => %{"message" => body}})

      assert_push_event(recipient, "grid_chat_message", %{
        storage_key: ^storage_key,
        message: %{id: id, body: ^body}
      })

      assert has_element?(recipient, "#grid-chat-messages #chat_messages-#{id}", body)
    end
  end

  test "restores local history in order without broadcasting, deduplicates it and clears it", %{
    conn: conn
  } do
    graph = insert_graph(%{title: "Local chat history"})
    Phoenix.PubSub.subscribe(Dialectic.PubSub, GridChat.topic(graph.title))
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}/graph")
    first = message("First saved message")
    second = message("Second saved message")

    render_hook(view, "restore_grid_chat", %{messages: [first, first, second, %{"bad" => true}]})

    assert has_element?(view, "#chat_messages-#{first.id}")
    assert has_element?(view, "#chat_messages-#{first.id} + #chat_messages-#{second.id}")
    assert has_element?(view, "#grid-chat-toggle[aria-label='Open viewer chat, 2 messages']")
    refute_received {:grid_chat_message, _}

    render_hook(view, "restore_grid_chat", %{messages: [message("Repeated restore")]})
    assert has_element?(view, "#grid-chat-toggle[aria-label='Open viewer chat, 2 messages']")

    view |> element("#grid-chat-clear-history") |> render_click()
    refute has_element?(view, "#chat_messages-#{first.id}")
    assert has_element?(view, "#grid-chat-toggle[aria-label='Open viewer chat']")

    storage_key = GridChat.storage_key(graph.title, nil)
    assert_push_event(view, "grid_chat_history_cleared", %{storage_key: ^storage_key})

    render_hook(view, "sync_grid_chat_history", %{messages: [second]})
    assert has_element?(view, "#chat_messages-#{second.id}")
    render_hook(view, "sync_grid_chat_history", %{messages: []})
    refute has_element?(view, "#chat_messages-#{second.id}")
    assert has_element?(view, "#grid-chat-toggle[aria-label='Open viewer chat']")
    refute_push_event(view, "grid_chat_history_cleared", %{storage_key: ^storage_key})
  end

  test "restoration is bounded and rejects malformed messages", %{conn: conn} do
    graph = insert_graph(%{title: "Bounded chat history"})
    {:ok, view, _} = live(conn, ~p"/g/#{graph.slug}/graph")
    messages = for index <- 1..105, do: message("Saved #{index}")
    render_hook(view, "restore_grid_chat", %{messages: messages})

    refute has_element?(view, "#chat_messages-#{hd(messages).id}")
    assert has_element?(view, "#chat_messages-#{List.last(messages).id}")
    assert has_element?(view, "#grid-chat-toggle[aria-label='Open viewer chat, 100 messages']")
  end

  test "storage keys isolate grids, guests and accounts" do
    user = %{id: 1}
    refute GridChat.storage_key("A", user) == GridChat.storage_key("B", user)
    refute GridChat.storage_key("A", user) == GridChat.storage_key("A", %{id: 2})
    refute GridChat.storage_key("A", user) == GridChat.storage_key("A", nil)
  end

  defp message(body) do
    %{
      id: Ecto.UUID.generate(),
      author: "Local viewer",
      author_id: nil,
      body: body,
      sent_at_label: "09:47"
    }
  end
end
