defmodule DialecticWeb.ActionToolbarComp do
  use DialecticWeb, :live_component

  alias DialecticWeb.GraphHelpers
  alias DialecticWeb.Utils.UserUtils

  @moduledoc """
  Node-level action toolbar for graph operations.

  ## Required Assigns
  - `:node` - The current node being operated on
  - `:user` - The user ID (for ownership checks)
  - `:current_user` - The current user struct
  - `:graph_id` - The graph ID
  - `:can_edit` - Boolean indicating if editing is allowed
  """

  defp delete_info(assigns) do
    node = assigns[:node]
    children = (node && (node.children || [])) || []
    live_children = Enum.reject(children, &Map.get(&1, :deleted, false))
    owner? = UserUtils.owner?(node, %{current_user: assigns[:current_user], user: assigns[:user]})
    locked? = assigns[:can_edit] == false
    deletable? = owner? && live_children == [] && !locked?

    title =
      cond do
        deletable? -> "Delete this node"
        locked? -> "Cannot delete: graph is locked"
        not owner? -> "Cannot delete: you are not the author"
        true -> "Cannot delete: this node has dependent responses"
      end

    %{deletable?: deletable?, title: title}
  end

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> assign_new(:public?, fn -> false end)
     |> assign_new(:focus_reply?, fn -> false end)
     |> assign_new(:question_reply_open?, fn -> false end)}
  end

  @impl true
  def handle_event("toggle_question_reply", _params, socket) do
    {:noreply, update(socket, :question_reply_open?, &(!&1))}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div
      class="relative mt-3 min-w-0 break-words sm:mt-4"
      data-external="true"
      data-role="action-toolbar"
    >
      <% delete = delete_info(assigns) %>
      <% question? = @node.class == "question" && !GraphHelpers.origin_node?(@node) %>
      <% unanswered? =
        question? &&
          !Enum.any?(@node.children || [], fn child ->
            !Map.get(child, :deleted, false) && !Map.get(child, :compound, false)
          end) %>
      <% disclose_reply? = unanswered? && @can_edit && !@focus_reply? %>
      <% show_reply? =
        !question? || @focus_reply? || (disclose_reply? && @question_reply_open?) ||
          (unanswered? && !@current_user) %>

      <button
        :if={disclose_reply?}
        id={"grid-question-follow-up-#{@node.id}"}
        type="button"
        phx-click="toggle_question_reply"
        phx-target={@myself}
        aria-expanded={to_string(@question_reply_open?)}
        aria-controls={"grid-node-reply-#{@node.id}"}
        class="daisy-btn daisy-btn-ghost daisy-btn-sm min-h-11 text-primary"
      >
        <.icon name="hero-chat-bubble-left-right" class="size-4" />
        {if(@question_reply_open?, do: "Hide response form", else: "Ask a follow-up")}
      </button>

      <div
        :if={show_reply? || disclose_reply?}
        id={"grid-node-reply-#{@node.id}"}
        hidden={!show_reply?}
        class={disclose_reply? && "mt-2"}
      >
        <.live_component
          :if={show_reply?}
          module={DialecticWeb.InquiryActionsComp}
          public?={@public?}
          id={"node-inquiry-actions-#{@node.id}"}
          context={:node}
          node={@node}
          user={@user}
          graph_id={@graph_id}
          can_edit={@can_edit}
          current_user={@current_user}
          form={@form}
          prompt_mode={@prompt_mode}
          ask_question={@ask_question}
        />
      </div>

      <div :if={@current_user} class="mt-1 flex items-center justify-end px-1">
        <button
          id={"delete-node-#{@graph_id}-#{@node.id}"}
          type="button"
          disabled={!delete.deletable?}
          phx-click={if(delete.deletable?, do: "delete_node")}
          phx-value-node={@node.id}
          data-confirm={if(delete.deletable?, do: "Are you sure you want to delete this node?")}
          aria-disabled={not delete.deletable?}
          data-disabled={not delete.deletable?}
          class="daisy-btn daisy-btn-ghost h-auto inline-flex items-center gap-1.5 rounded-lg px-2 py-1.5 text-xs font-medium text-error transition hover:bg-error/12 disabled:cursor-not-allowed disabled:text-muted-content disabled:hover:bg-transparent"
          title={delete.title}
        >
          <.icon name="hero-trash" class="h-3.5 w-3.5" />
          <span>Delete node</span>
        </button>

        <span
          :if={@can_edit == false}
          class="ml-1.5 inline-flex items-center gap-1 text-[11px] font-medium text-warning"
          title="Graph is locked; editing is disabled"
        >
          <.icon name="hero-lock-closed" class="h-3 w-3" /> Locked
        </span>
      </div>
    </div>
    """
  end
end
