defmodule DialecticWeb.GridChat do
  @moduledoc false

  alias Dialectic.Accounts.User
  alias DialecticWeb.Presence
  alias Phoenix.PubSub
  import Phoenix.Component, only: [assign: 2]
  import Phoenix.LiveView, only: [attach_hook: 4, connected?: 1]

  @max_message_length 500
  @message_stream_limit -100
  @message_count_limit abs(@message_stream_limit)

  def mount(socket, graph_id) do
    socket = assign(socket, default_assigns())
    if connected?(socket), do: subscribe(socket, graph_id)

    socket
    |> init_streams(graph_id)
    |> attach_hook(:grid_chat_events, :handle_event, &handle_event/3)
    |> attach_hook(:grid_chat_messages, :handle_info, &handle_info/2)
  end

  defp handle_event("send_grid_chat", %{"grid_chat" => %{"message" => message}}, socket),
    do: {:halt, send_message(socket, message)}

  defp handle_event("open_grid_chat", _params, socket), do: {:halt, open(socket)}

  defp handle_event("restore_grid_chat", %{"messages" => messages}, socket),
    do: {:halt, restore_history(socket, messages)}

  defp handle_event("sync_grid_chat_history", %{"messages" => messages}, socket),
    do: {:halt, sync_history(socket, messages)}

  defp handle_event("clear_grid_chat_history", _params, socket),
    do: {:halt, clear_history(socket)}

  defp handle_event(_event, _params, socket), do: {:cont, socket}

  defp handle_info({Presence, {:join, presence}}, socket),
    do: {:halt, handle_presence_join(socket, presence)}

  defp handle_info({Presence, {:leave, presence}}, socket),
    do: {:halt, handle_presence_leave(socket, presence)}

  defp handle_info({:grid_chat_message, message}, socket),
    do: {:halt, insert_message(socket, message)}

  defp handle_info(_message, socket), do: {:cont, socket}

  defp default_assigns do
    %{
      presence_count: 0,
      chat_avatar_url: nil,
      chat_avatar_loading?: false,
      chat_avatar_loaded?: false,
      chat_message_count: 0,
      chat_message_ids: [],
      chat_history_restored?: false,
      chat_form: empty_form()
    }
  end

  defp empty_form, do: Phoenix.Component.to_form(%{}, as: :grid_chat)

  def topic(graph_id), do: "grid_chat:#{graph_id}"

  def storage_key(graph_id, user) do
    viewer = if user, do: "user:#{user.id}", else: "guest"
    "grid-chat:v1:#{viewer}:#{URI.encode_www_form(graph_id)}"
  end

  defp subscribe(socket, graph_id) do
    PubSub.subscribe(Dialectic.PubSub, topic(graph_id))

    presence_key = presence_key(socket)

    Presence.track_user(presence_key, %{
      id: presence_key,
      graph_id: graph_id,
      display_name: base_display_name(socket.assigns[:current_user]),
      avatar_url: socket.assigns[:chat_avatar_url]
    })

    Presence.subscribe()
  end

  defp init_streams(socket, graph_id) do
    presences =
      if connected?(socket) do
        list_online_presences(graph_id)
      else
        []
      end

    socket
    |> Phoenix.LiveView.stream(:presences, presences)
    |> Phoenix.LiveView.stream(:chat_messages, [])
    |> Phoenix.Component.assign(:presence_count, length(presences))
  end

  defp send_message(socket, message) do
    message = normalize_message(message)
    socket = Phoenix.Component.assign(socket, :chat_form, empty_form())

    if message == "" do
      socket
    else
      PubSub.broadcast(
        Dialectic.PubSub,
        topic(socket.assigns.graph_id),
        {:grid_chat_message, build_message(socket, message)}
      )

      Phoenix.LiveView.push_event(socket, "clear_grid_chat_form", %{})
    end
  end

  defp open(socket) do
    socket
    |> maybe_load_avatar()
    |> update_presence_avatar()
    |> refresh_presences()
  end

  defp handle_presence_join(socket, presence) do
    if connected_to_graph?(presence, socket.assigns.graph_id) do
      refresh_presences(socket)
    else
      socket
    end
  end

  defp handle_presence_leave(socket, _presence), do: refresh_presences(socket)

  defp insert_message(socket, message) do
    if message.id in socket.assigns.chat_message_ids do
      socket
    else
      ids = Enum.take(socket.assigns.chat_message_ids ++ [message.id], -@message_count_limit)

      socket
      |> Phoenix.LiveView.stream_insert(:chat_messages, message,
        at: -1,
        limit: @message_stream_limit
      )
      |> assign_message_ids(ids)
      |> Phoenix.LiveView.push_event("grid_chat_message", %{
        storage_key: storage_key(socket.assigns.graph_id, socket.assigns[:current_user]),
        message: message
      })
    end
  end

  defp restore_history(%{assigns: %{chat_history_restored?: true}} = socket, _messages),
    do: socket

  defp restore_history(socket, messages) when is_list(messages) do
    messages =
      messages
      |> Enum.take(-@message_count_limit)
      |> Enum.map(&restore_message/1)
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq_by(& &1.id)
      |> Enum.reject(&(&1.id in socket.assigns.chat_message_ids))

    ids =
      Enum.take(
        Enum.map(messages, & &1.id) ++ socket.assigns.chat_message_ids,
        -@message_count_limit
      )

    socket
    |> Phoenix.LiveView.stream(:chat_messages, Enum.reverse(messages),
      at: 0,
      limit: @message_stream_limit
    )
    |> assign_message_ids(ids)
    |> Phoenix.Component.assign(:chat_history_restored?, true)
  end

  defp restore_history(socket, _messages), do: socket

  defp sync_history(socket, messages) when is_list(messages) do
    socket
    |> Phoenix.LiveView.stream(:chat_messages, [], reset: true)
    |> assign_message_ids([])
    |> Phoenix.Component.assign(:chat_history_restored?, false)
    |> restore_history(messages)
  end

  defp sync_history(socket, _messages), do: socket

  defp clear_history(socket) do
    socket
    |> Phoenix.LiveView.stream(:chat_messages, [], reset: true)
    |> assign_message_ids([])
    |> Phoenix.Component.assign(:chat_history_restored?, true)
    |> Phoenix.LiveView.push_event("grid_chat_history_cleared", %{
      storage_key: storage_key(socket.assigns.graph_id, socket.assigns[:current_user])
    })
  end

  defp assign_message_ids(socket, ids) do
    Phoenix.Component.assign(socket,
      chat_message_ids: ids,
      chat_message_count: length(ids)
    )
  end

  defp restore_message(
         %{
           "id" => id,
           "author" => author,
           "body" => body,
           "sent_at_label" => sent_at_label
         } = message
       )
       when is_binary(id) and is_binary(author) and is_binary(body) and
              is_binary(sent_at_label) do
    with {:ok, id} <- Ecto.UUID.cast(id),
         true <- String.length(author) in 1..100,
         true <- String.length(body) in 1..@max_message_length,
         true <- Regex.match?(~r/^\d{2}:\d{2}$/, sent_at_label) do
      author_id = message["author_id"]
      avatar_url = message["author_avatar_url"]

      %{
        id: id,
        author: author,
        author_id: if(is_integer(author_id) and author_id > 0, do: author_id),
        author_initials: initials_for_name(author),
        author_avatar_url: safe_avatar_url(avatar_url),
        body: body,
        sent_at_label: sent_at_label
      }
    else
      _ -> nil
    end
  end

  defp restore_message(_message), do: nil

  defp safe_avatar_url(url) when is_binary(url) and byte_size(url) <= 2048 do
    case URI.parse(url) do
      %URI{scheme: "https", host: host} when is_binary(host) -> url
      %URI{scheme: nil, host: nil, path: "/" <> _} -> url
      _ -> nil
    end
  end

  defp safe_avatar_url(_url), do: nil

  def initials_for_name(name) do
    name
    |> to_string()
    |> String.split(~r/[\s_-]+/, trim: true)
    |> Enum.take(2)
    |> Enum.map(fn part ->
      part
      |> String.graphemes()
      |> List.first("")
    end)
    |> Enum.join()
    |> String.upcase()
    |> case do
      "" -> "?"
      initials -> initials
    end
  end

  defp normalize_message(message) do
    message
    |> to_string()
    |> String.trim()
    |> String.slice(0, @max_message_length)
  end

  defp maybe_load_avatar(%{assigns: %{chat_avatar_loaded?: true}} = socket), do: socket

  defp maybe_load_avatar(%{assigns: %{chat_avatar_loading?: true}} = socket), do: socket

  defp maybe_load_avatar(%{assigns: %{chat_avatar_url: url}} = socket)
       when is_binary(url) and url != "",
       do: Phoenix.Component.assign(socket, :chat_avatar_loaded?, true)

  defp maybe_load_avatar(%{assigns: %{current_user: %User{avatar_path: avatar_path}}} = socket)
       when is_binary(avatar_path) and avatar_path != "" do
    socket
    |> Phoenix.Component.assign(:chat_avatar_url, avatar_path)
    |> Phoenix.Component.assign(:chat_avatar_loaded?, true)
  end

  defp maybe_load_avatar(socket), do: Phoenix.Component.assign(socket, :chat_avatar_loaded?, true)

  defp update_presence_avatar(%{assigns: %{chat_avatar_url: avatar_url}} = socket)
       when is_binary(avatar_url) and avatar_url != "" do
    if connected?(socket) do
      presence_key = presence_key(socket)

      _ =
        Presence.update(self(), "online_users", presence_key, fn meta ->
          meta
          |> Map.put(:id, presence_key)
          |> Map.put(:graph_id, socket.assigns.graph_id)
          |> Map.put(:display_name, base_display_name(socket.assigns[:current_user]))
          |> Map.put(:avatar_url, avatar_url)
        end)
    end

    socket
  end

  defp update_presence_avatar(socket), do: socket

  defp refresh_presences(socket), do: refresh_presences(socket, socket.assigns.graph_id)

  defp refresh_presences(socket, graph_id) do
    presences = list_online_presences(graph_id)

    socket
    |> Phoenix.LiveView.stream(:presences, presences, reset: true)
    |> Phoenix.Component.assign(:presence_count, length(presences))
  end

  defp build_message(socket, message) do
    author = display_name(socket)

    %{
      id: Ecto.UUID.generate(),
      author_id: socket.assigns[:current_user] && socket.assigns.current_user.id,
      author: author,
      author_initials: initials_for_name(author),
      author_avatar_url: socket.assigns[:chat_avatar_url],
      body: message,
      sent_at_label: Calendar.strftime(DateTime.utc_now(), "%H:%M")
    }
  end

  defp display_name(%{assigns: %{current_user: %User{} = user}}), do: User.display_name(user)

  defp display_name(socket) do
    socket.assigns.graph_id
    |> guest_labels_by_key()
    |> Map.get(presence_key(socket), "Guest")
  end

  defp base_display_name(%User{} = user), do: User.display_name(user)
  defp base_display_name(_user), do: "Guest"

  defp presence_key(%{assigns: %{current_user: %User{id: user_id}}}) when not is_nil(user_id),
    do: "user:#{user_id}"

  defp presence_key(%{assigns: _assigns, id: socket_id})
       when is_binary(socket_id) and socket_id != "",
       do: "guest:#{socket_id}"

  defp presence_key(%{id: id}) when is_binary(id) and id != "", do: id

  defp presence_key(%{metas: [meta | _]}) do
    Map.get(meta, :id) || Map.get(meta, "id")
  end

  defp presence_key(_socket), do: "guest:#{:erlang.phash2(self())}"

  defp connected_to_graph?(%{metas: metas}, graph_id) do
    Enum.any?(metas, fn meta ->
      Map.get(meta, :graph_id) == graph_id or Map.get(meta, "graph_id") == graph_id
    end)
  end

  defp connected_to_graph?(_presence, _graph_id), do: false

  defp list_online_presences(graph_id) do
    presences = Presence.list_online_users(graph_id)
    labels_by_key = guest_labels_by_key(presences)

    Enum.map(presences, fn presence ->
      case Map.fetch(labels_by_key, presence_key(presence)) do
        {:ok, label} -> put_presence_display_name(presence, label)
        :error -> presence
      end
    end)
  end

  defp guest_labels_by_key(graph_id) when is_binary(graph_id) do
    graph_id
    |> Presence.list_online_users()
    |> guest_labels_by_key()
  end

  defp guest_labels_by_key(presences) when is_list(presences) do
    presences
    |> Enum.map(&presence_key/1)
    |> Enum.filter(&guest_key?/1)
    |> Enum.sort()
    |> Enum.with_index(1)
    |> Map.new(fn
      {key, 1} -> {key, "Guest"}
      {key, index} -> {key, "Guest #{index}"}
    end)
  end

  defp guest_key?("guest:" <> _socket_id), do: true
  defp guest_key?(_key), do: false

  defp put_presence_display_name(%{metas: metas} = presence, label) when is_list(metas) do
    %{presence | metas: Enum.map(metas, &Map.put(&1, :display_name, label))}
  end

  defp put_presence_display_name(presence, _label), do: presence
end
