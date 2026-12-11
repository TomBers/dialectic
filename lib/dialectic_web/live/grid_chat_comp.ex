defmodule DialecticWeb.GridChatComp do
  @moduledoc false
  use DialecticWeb, :html

  attr :layout_target, :string, required: true
  attr :message_count, :integer, default: 0

  def grid_chat_toggle(assigns) do
    ~H"""
    <button
      id="grid-chat-toggle"
      type="button"
      phx-click={JS.dispatch("toggle-panel", to: @layout_target, detail: %{id: "chat-drawer"})}
      data-panel-toggle="chat-drawer"
      class="daisy-btn daisy-btn-ghost h-auto workspace-action"
      aria-controls="chat-drawer"
      aria-expanded="false"
      aria-label={chat_toggle_label(@message_count)}
      title="Grid chat"
    >
      <span class="inline-flex items-center gap-1" aria-hidden="true">
        <.icon name="hero-chat-bubble-left-right" class="h-4 w-4" />
        <span
          :if={@message_count > 0}
          class="daisy-badge daisy-badge-soft daisy-badge-info daisy-badge-xs min-w-4 px-1 tabular-nums"
        >
          {@message_count}
        </span>
      </span>
      <span class="workspace-action-label">Chat</span>
    </button>
    """
  end

  attr :presences, :any, required: true
  attr :graph_id, :string, required: true
  attr :messages, :any, required: true
  attr :chat_form, :any, required: true
  attr :presence_count, :integer, default: 0
  attr :current_user, :any, default: nil
  attr :layout_target, :string, required: true
  attr :position_class, :string, default: "absolute inset-y-0"

  def grid_chat_drawer(assigns) do
    ~H"""
    <div
      id="chat-drawer"
      data-right-drawer
      role="region"
      aria-labelledby="grid-chat-title"
      class={[
        "right-0 z-50 w-0 overflow-hidden border-l border-line/90 bg-base-100 opacity-0 shadow-[-28px_0_50px_-40px_color-mix(in_oklab,_var(--color-info)_13%,_transparent)] transform translate-x-full transition-all duration-300 ease-in-out",
        @position_class
      ]}
    >
      <div class="flex h-full min-h-0 flex-col">
        <div class="border-b border-line/90 bg-base-100/92 px-4 py-3 backdrop-blur">
          <div class="flex items-start justify-between gap-3">
            <div class="min-w-0">
              <h2 id="grid-chat-title" class="text-lg font-semibold text-base-content">Chat</h2>
              <p id="grid-chat-viewer-count" class="text-xs text-muted-content">
                {viewer_count_label(@presence_count)}
              </p>
            </div>
            <div class="flex shrink-0 items-center gap-1.5">
              <button
                id="grid-chat-invite"
                type="button"
                phx-click="open_share_modal"
                class="daisy-btn daisy-btn-outline daisy-btn-sm inline-flex h-9 items-center gap-1.5 rounded-xl border border-primary/35 bg-base-100 px-2.5 text-xs font-semibold text-primary hover:bg-primary/12"
                aria-label="Invite people to this grid"
                title="Invite people"
              >
                <.icon name="hero-user-plus" class="h-4 w-4" />
                <span>Invite</span>
              </button>
              <button
                id="grid-chat-close"
                data-panel-close
                type="button"
                phx-click={
                  JS.dispatch("toggle-panel", to: @layout_target, detail: %{id: "chat-drawer"})
                }
                class="daisy-btn daisy-btn-outline daisy-btn-sm inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-xl border border-line bg-base-100/90 text-muted-content shadow-sm transition hover:border-line hover:bg-base-200 hover:text-base-content"
                aria-label="Close viewer chat"
                title="Close panel"
              >
                <.icon name="hero-x-mark" class="h-4 w-4" />
              </button>
            </div>
          </div>

          <div class="mt-2 rounded-xl border border-line/80 bg-base-200/80 px-2 py-1.5 ring-1 ring-line/80">
            <div class="flex items-center gap-1.5">
              <p class="shrink-0 text-[10px] font-semibold uppercase tracking-[0.14em] text-muted-content">
                Online
              </p>
              <div
                id="grid-chat-viewers"
                phx-update="stream"
                tabindex="0"
                role="region"
                aria-label="People viewing this grid"
                class="flex min-w-0 flex-1 items-center gap-1.5 overflow-x-auto"
              >
                <span
                  id="grid-chat-viewers-empty"
                  class="daisy-badge daisy-badge-sm h-auto hidden only:flex shrink-0 rounded-full border border-line bg-base-100 px-2 py-0.5 text-[11px] text-muted-content shadow-sm"
                >
                  Just you
                </span>
                <div
                  :for={{presence_dom_id, presence} <- @presences}
                  id={presence_dom_id}
                  class="inline-flex max-w-full shrink-0 items-center gap-1.5 rounded-full border border-line/90 bg-base-100 px-2 py-1 text-[11px] font-medium text-base-content shadow-sm ring-1 ring-line/80"
                  title={presence_title(presence)}
                >
                  <span class="relative inline-flex h-5 w-5 shrink-0 items-center justify-center overflow-visible rounded-full bg-primary/12 text-[8px] font-bold uppercase text-primary">
                    <img
                      :if={avatar_url?(presence_avatar_url(presence))}
                      src={presence_avatar_url(presence)}
                      alt={presence_avatar_alt(presence)}
                      class="h-5 w-5 rounded-full object-cover"
                    />
                    <span :if={!avatar_url?(presence_avatar_url(presence))}>
                      {presence_initials(presence)}
                    </span>
                  </span>
                  <span class="truncate">{presence_label(presence)}</span>
                  <span
                    :if={presence_session_count(presence) > 1}
                    class="daisy-badge daisy-badge-sm h-auto shrink-0 rounded-full bg-base-300 px-1.5 py-0.5 text-[10px] font-semibold text-muted-content ring-1 ring-inset ring-line"
                  >
                    {presence_session_count(presence)}
                  </span>
                </div>
              </div>
            </div>
          </div>
          <div class="mt-2 flex items-center justify-between gap-2 text-[11px] text-muted-content">
            <p
              id="grid-chat-history-status"
              phx-hook="GridChatHistory"
              phx-update="ignore"
              data-storage-key={DialecticWeb.GridChat.storage_key(@graph_id, @current_user)}
              role="status"
            >
              Last 100 messages saved in this browser only.
            </p>
            <button
              id="grid-chat-clear-history"
              type="button"
              phx-click="clear_grid_chat_history"
              class="daisy-btn daisy-btn-link h-auto shrink-0 underline hover:text-base-content"
            >
              Clear history
            </button>
          </div>
        </div>

        <div
          id="grid-chat-messages"
          phx-update="stream"
          phx-hook="ChatScroll"
          tabindex="0"
          role="region"
          aria-label="Grid chat messages"
          class="min-h-0 flex-1 space-y-0.5 overflow-y-auto bg-base-200 px-2.5 py-3"
        >
          <div
            id="grid-chat-messages-empty"
            class="hidden only:flex h-full items-center justify-center px-3 py-10 text-center"
          >
            <div class="max-w-sm">
              <p class="text-sm font-semibold text-base-content">No messages yet</p>
              <p class="mt-1 text-sm leading-6 text-muted-content">
                Send a message to the people viewing this grid.
              </p>
            </div>
          </div>
          <div :for={{message_dom_id, message} <- @messages} id={message_dom_id}>
            <div class={message_row_classes(message, @current_user)}>
              <div class="min-w-0">
                <div class="flex flex-wrap items-baseline gap-x-1.5 gap-y-0.5">
                  <span class={[
                    "inline-flex h-4 w-4 shrink-0 translate-y-0.5 items-center justify-center overflow-hidden rounded-full text-[7px] font-bold uppercase ring-1 ring-line/90",
                    authored_by_current_user?(message, @current_user) &&
                      "bg-primary text-primary-content",
                    !authored_by_current_user?(message, @current_user) &&
                      "bg-neutral text-base-content"
                  ]}>
                    <img
                      :if={avatar_url?(message_avatar_url(message))}
                      src={message_avatar_url(message)}
                      alt={message_avatar_alt(message)}
                      class="h-4 w-4 object-cover"
                    />
                    <span :if={!avatar_url?(message_avatar_url(message))}>
                      {message.author_initials}
                    </span>
                  </span>
                  <span class="inline-flex items-baseline gap-x-1.5 leading-5">
                    <span class={message_author_classes(message, @current_user)}>
                      {message.author}
                    </span>
                    <span class="text-[11px] font-medium leading-4 text-muted-content">
                      {message.sent_at_label}
                    </span>
                  </span>
                  <p class={message_body_classes(message, @current_user)}>
                    {message_body_html(message)}
                  </p>
                </div>
              </div>
            </div>
          </div>
        </div>

        <div class="border-t border-line/90 bg-base-100/94 px-2.5 py-2 backdrop-blur">
          <.form
            for={@chat_form}
            id="grid-chat-form"
            phx-submit="send_grid_chat"
            phx-hook="GridChatForm"
            phx-update="ignore"
            data-storage-key={DialecticWeb.GridChat.storage_key(@graph_id, @current_user)}
            class="flex items-end gap-2"
          >
            <div class="min-w-0 flex-1 [&_label]:sr-only">
              <.input
                field={@chat_form[:message]}
                type="textarea"
                label="Message viewers"
                placeholder="Message everyone viewing this grid"
                maxlength="500"
                autocomplete="off"
                rows="1"
                phx-hook="AutoExpandTextarea"
                class="daisy-textarea box-border block w-full overflow-hidden rounded-xl border border-line/90 bg-base-100 px-3 py-2 text-sm leading-5 text-base-content shadow-[inset_0_1px_2px_color-mix(in_oklab,_var(--color-info)_1%,_transparent)] transition placeholder:text-muted-content focus:border-accent/35 focus:outline-hidden focus:ring-4 focus:ring-accent/80 resize-none min-h-[2.5rem] [--auto-expand-max-height:9rem] [--auto-expand-border-threshold:6]"
              />
            </div>
            <button
              type="submit"
              class="daisy-btn daisy-btn-secondary daisy-btn-square shrink-0"
              aria-label="Send message"
              title="Send"
            >
              <.icon name="hero-paper-airplane" class="h-4 w-4" />
            </button>
          </.form>
        </div>
      </div>
    </div>
    """
  end

  defp viewer_count_label(1), do: "1 viewer"
  defp viewer_count_label(count), do: "#{count} viewers"

  defp authored_by_current_user?(%{author_id: author_id}, %{id: current_user_id})
       when not is_nil(author_id) and not is_nil(current_user_id) do
    author_id == current_user_id
  end

  defp authored_by_current_user?(_message, _current_user), do: false

  defp message_row_classes(message, current_user) do
    [
      "-mx-1 rounded-xl px-1 py-1.5 transition-colors",
      authored_by_current_user?(message, current_user) && "hover:bg-accent/7",
      !authored_by_current_user?(message, current_user) && "hover:bg-base-300/80"
    ]
  end

  defp message_author_classes(message, current_user) do
    [
      "text-[12px] font-semibold leading-5",
      authored_by_current_user?(message, current_user) && "text-accent",
      !authored_by_current_user?(message, current_user) && "text-base-content"
    ]
  end

  defp message_body_classes(message, current_user) do
    [
      "min-w-0 flex-[1_1_100%] break-words text-left text-sm leading-5 [overflow-wrap:anywhere] sm:flex-1",
      authored_by_current_user?(message, current_user) && "text-base-content",
      !authored_by_current_user?(message, current_user) && "text-base-content"
    ]
  end

  defp message_body_html(message) do
    message
    |> message_body_text()
    |> String.split(~r/\R/u, trim: false)
    |> Enum.map_join("<br>", fn line ->
      line
      |> html_escape()
      |> safe_to_string()
    end)
    |> raw()
  end

  defp message_body_text(message), do: String.trim(to_string(message.body || ""))

  defp avatar_url?(url), do: is_binary(url) and url != ""

  defp chat_toggle_label(message_count) when is_integer(message_count) and message_count > 0,
    do: "Open viewer chat, #{message_count_label(message_count)}"

  defp chat_toggle_label(_message_count), do: "Open viewer chat"

  defp message_count_label(1), do: "1 message"
  defp message_count_label(count), do: "#{count} messages"

  defp presence_avatar_url(presence) do
    presence
    |> presence_first_meta()
    |> avatar_url_from_meta()
  end

  defp presence_avatar_alt(presence), do: "#{presence_label(presence)} profile image"

  defp message_avatar_url(message) do
    Map.get(message, :author_avatar_url) || Map.get(message, "author_avatar_url")
  end

  defp message_avatar_alt(message), do: "#{Map.get(message, :author, "Guest")} profile image"

  defp avatar_url_from_meta(%{avatar_url: avatar_url}) when is_binary(avatar_url),
    do: avatar_url

  defp avatar_url_from_meta(%{"avatar_url" => avatar_url}) when is_binary(avatar_url),
    do: avatar_url

  defp avatar_url_from_meta(_meta), do: nil

  defp presence_label(presence) do
    presence
    |> presence_first_meta()
    |> case do
      %{display_name: display_name} when is_binary(display_name) and display_name != "" ->
        display_name

      %{"display_name" => display_name} when is_binary(display_name) and display_name != "" ->
        display_name

      _ ->
        "Guest"
    end
  end

  defp presence_initials(presence) do
    presence
    |> presence_label()
    |> DialecticWeb.GridChat.initials_for_name()
  end

  defp presence_session_count(%{metas: metas}) when is_list(metas), do: length(metas)
  defp presence_session_count(_presence), do: 1

  defp presence_title(presence) do
    label = presence_label(presence)
    session_count = presence_session_count(presence)

    if session_count > 1 do
      "#{label} (#{session_count} sessions)"
    else
      label
    end
  end

  defp presence_first_meta(%{metas: [meta | _]}), do: meta
  defp presence_first_meta(_presence), do: %{}
end
