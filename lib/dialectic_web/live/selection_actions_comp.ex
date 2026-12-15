defmodule DialecticWeb.SelectionActionsComp do
  @moduledoc """
  LiveComponent for handling text selection actions.

  Provides a modal interface for creating highlights, explanations,
  questions, pros/cons, and related ideas from selected text.
  """
  use DialecticWeb, :live_component

  alias Dialectic.Highlights
  alias DialecticWeb.GraphHelpers

  @critical_tool_actions %{
    "clarify" => :clarify,
    "assumptions" => :assumptions,
    "counterexample" => :counterexample,
    "implications" => :implications,
    "blind_spots" => :blind_spots,
    "says_who" => :says_who,
    "who_disagrees" => :who_disagrees,
    "steel_man" => :steel_man,
    "what_if" => :what_if
  }

  @selection_actions Map.merge(@critical_tool_actions, %{
                       "explain" => :explain,
                       "highlight_only" => :highlight_only,
                       "share_quote" => :share_quote,
                       "pros_cons" => :pros_cons,
                       "related_ideas" => :related_ideas,
                       "ask_question" => :ask_question,
                       "comment" => :comment
                     })

  @impl true
  def mount(socket), do: {:ok, socket}

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> assign_new(:public?, fn -> false end)
     |> assign_new(:highlight_only, fn -> false end)
     |> assign_new(:context, fn -> :selection end)
     |> assign_new(:simple_response?, fn -> false end)
     |> assign_new(:prompt_mode, fn -> "university" end)
     |> assign_new(:presentation, fn -> :modal end)
     |> assign_new(:node_id, fn -> nil end)
     |> assign_new(:answer_title, fn -> nil end)
     |> assign_new(:bookmarked, fn -> false end)
     |> assign_new(:trigger_id, fn -> nil end)}
  end

  @impl true
  def handle_event(
        "action",
        %{"nodeId" => node_id} = params,
        %{assigns: %{context: :answer}} = socket
      )
      when is_binary(node_id) do
    send(self(), {:answer_action, params})
    {:noreply, socket}
  end

  def handle_event(
        "action",
        %{
          "action" => action_key,
          "selectedText" => selected_text,
          "nodeId" => node_id,
          "offsets" => %{"start" => start_offset, "end" => end_offset} = offsets
        } = params,
        socket
      )
      when is_binary(selected_text) and selected_text != "" and is_binary(node_id) and
             is_integer(start_offset) and start_offset >= 0 and is_integer(end_offset) and
             start_offset < end_offset do
    with {:ok, action} <- Map.fetch(@selection_actions, action_key),
         :ok <- allowed_action(socket, action),
         :ok <- GraphHelpers.validate_selection_target(socket, action, node_id),
         {:ok, extra_params} <- action_input(action, params) do
      highlight =
        Highlights.get_highlight_for_selection(
          socket.assigns.graph_id,
          node_id,
          start_offset,
          end_offset,
          socket.assigns.current_user.id
        )

      selection_params = %{
        action: action,
        request_id: Map.get(params, "request_id"),
        selected_text: selected_text,
        node_id: node_id,
        offsets: offsets,
        highlight: highlight
      }

      send(self(), {:selection_action, Map.merge(selection_params, extra_params)})
      {:noreply, socket}
    else
      error ->
        message =
          case error do
            {:error, message} -> message
            _ -> "Choose an available passage action."
          end

        {:noreply,
         push_event(socket, "selection:result", %{
           request_id: params["request_id"],
           status: "error",
           message: message
         })}
    end
  end

  def handle_event("action", params, socket),
    do:
      {:noreply,
       push_event(socket, "selection:result", %{
         request_id: params["request_id"],
         status: "error",
         message: "Select a passage to continue."
       })}

  defp allowed_action(%{assigns: %{highlight_only: true}}, action) when action != :highlight_only,
    do: {:error, "Reader view supports highlights only"}

  defp allowed_action(_socket, _action), do: :ok

  defp action_input(action, params) when action in [:ask_question, :comment] do
    case GraphHelpers.inquiry_content(params["input"]) do
      "" -> {:error, "Write a comment or question first."}
      content -> {:ok, %{if(action == :comment, do: :comment, else: :question) => content}}
    end
  end

  defp action_input(_action, _params), do: {:ok, %{}}

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id={@id}
      data-graph-id={@graph_id}
      data-can-edit={to_string(@can_edit)}
      data-action-context={@context}
      data-presentation={@presentation}
      data-node-id={@node_id}
      data-answer-title={@answer_title}
      data-bookmarked={to_string(@bookmarked)}
      data-trigger-id={@trigger_id}
      data-draft-key={"#{@context}-drafts:#{@graph_id}:#{if(@current_user, do: @current_user.id, else: "guest")}"}
      data-guest-draft-key={if(@current_user, do: "#{@context}-drafts:#{@graph_id}:guest")}
    >
      <div
        :if={@context == :selection}
        id={"passage-toolbar-#{@id}"}
        data-passage-toolbar
        phx-update="ignore"
        hidden
        role="group"
        aria-label="Passage actions"
        class="fixed z-[10010] max-w-[calc(100vw-1rem)] rounded-xl border border-strong-line bg-base-100 p-1 shadow-lg"
      >
        <div class="flex flex-wrap items-center gap-1">
          <button
            type="button"
            id={"passage-ask-#{@id}"}
            data-passage-action="ask"
            class="daisy-btn daisy-btn-primary min-h-10 h-auto px-3 text-sm"
          >
            <.icon name="hero-chat-bubble-left-right" class="size-4" /> Ask about this
          </button>
          <button
            :if={@current_user && @can_edit}
            type="button"
            id={"passage-highlight-#{@id}"}
            data-passage-action="highlight_only"
            class="daisy-btn daisy-btn-ghost min-h-10 h-auto px-2 text-sm"
          >Highlight</button>
          <button
            type="button"
            id={"passage-copy-#{@id}"}
            data-passage-action="copy"
            class="daisy-btn daisy-btn-ghost min-h-10 h-auto px-2 text-sm"
          >Copy</button>
          <button
            :if={@current_user && @can_edit}
            type="button"
            id={"passage-share-#{@id}"}
            data-passage-action="share_quote"
            title="Save highlight and share quote"
            aria-label="Save highlight and share quote"
            class="daisy-btn daisy-btn-ghost min-h-10 h-auto px-2"
          >
            <.icon name="hero-share" class="size-4" />
          </button>
        </div>
      </div>
      <dialog
        :if={@presentation == :modal}
        id={"selection-actions-modal-#{@id}"}
        class="daisy-modal"
        phx-update="ignore"
        aria-labelledby={"selection-actions-focus-#{@id}"}
      >
        <div class="daisy-modal-box flex max-h-[88dvh] max-w-[620px] flex-col overflow-hidden border border-line p-0">
          <header class="flex shrink-0 items-center justify-between gap-3 border-b border-line px-4 py-2 sm:px-5">
            <h2
              id={"selection-actions-focus-#{@id}"}
              data-selection-dialog
              tabindex="-1"
              autofocus
              class="text-base font-semibold"
            >
              {cond do
                @context == :answer -> "Respond to this answer"
                @highlight_only -> "Save selected passage"
                true -> "Ask about this passage"
              end}
            </h2>
            <button
              id={"selection-actions-close-#{@id}"}
              type="button"
              data-selection-close
              class="daisy-btn daisy-btn-circle daisy-btn-neutral min-h-11 min-w-11 shrink-0"
              aria-label={
                if(@context == :answer, do: "Close answer actions", else: "Close selection actions")
              }
            >
              <.icon name="hero-x-mark" class="size-5" />
            </button>
          </header>
          <.action_content {assigns} />
        </div>
        <div class="daisy-modal-backdrop">
          <button
            id={"selection-actions-backdrop-#{@id}"}
            type="button"
            data-selection-close
            tabindex="-1"
            aria-label="Dismiss dialog"
          ></button>
        </div>
      </dialog>
      <div
        :if={@presentation == :drawer}
        id={"selection-actions-modal-#{@id}"}
        phx-update="ignore"
        class="hidden rounded-xl border border-line bg-base-100"
        aria-hidden="true"
      >
        <div
          id={"selection-actions-focus-#{@id}"}
          role="region"
          data-selection-dialog
          tabindex="-1"
          aria-label="Response form"
        >
          <.action_content {assigns} />
        </div>
      </div>
    </div>
    """
  end

  defp action_content(assigns) do
    ~H"""
    <div class={[
      "relative",
      if(@presentation == :drawer,
        do: "p-2 sm:p-3",
        else: "min-h-0 overflow-y-auto overscroll-contain p-4 sm:p-5"
      )
    ]}>
      <div :if={@presentation == :drawer} id={"answer-context-#{@id}"} class="mb-3 px-1 text-sm">
        <span class="text-muted-content">Responding to</span>
        <span data-selection-text class="font-semibold wrap-anywhere">{@answer_title}</span>
      </div>
      <div :if={@presentation == :modal}>
        <blockquote
          id={"selection-actions-passage-#{@id}"}
          data-selection-text
          class="rounded-e-field border-s-2 border-primary/60 bg-base-200 px-3 py-2 font-serif text-lg font-medium leading-snug wrap-anywhere sm:text-xl"
        >
        </blockquote>
        <button
          :if={@context == :selection}
          id={"selection-actions-copy-#{@id}"}
          type="button"
          data-selection-copy
          class="daisy-btn daisy-btn-outline daisy-btn-sm mt-2"
        >
          <span data-selection-copy-icon>
            <.icon name="hero-clipboard-document" class="size-3.5" />
          </span>
          <span data-selection-copy-check class="hidden text-success">
            <.icon name="hero-check" class="size-3.5" />
          </span>
          <span data-selection-copy-label aria-live="polite">Copy text</span>
        </button>
      </div>

      <section
        :if={!@current_user && @context == :selection}
        id={"selection-sign-in-required-#{@id}"}
        aria-labelledby={"selection-sign-in-title-#{@id}"}
        class="mt-5 rounded-xl border border-line bg-base-300 p-4 sm:p-5"
      >
        <h2 id={"selection-sign-in-title-#{@id}"} class="text-xl font-semibold text-base-content">
          Log in to use this passage
        </h2>
        <p class="mt-2 text-sm leading-6 text-base-content">
          Highlight it, ask a follow-up or respond with your own thoughts.
        </p>
        <div class="mt-4 flex flex-col gap-2 sm:flex-row">
          <.link
            id={"selection-log-in-#{@id}"}
            href={~p"/users/log_in"}
            class="daisy-btn daisy-btn-primary h-auto inline-flex min-h-11 items-center justify-center rounded-lg px-5 py-2.5 text-sm font-semibold focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
          >
            Log in
          </.link>
          <.link
            id={"selection-sign-up-#{@id}"}
            href={~p"/users/register"}
            class="daisy-btn daisy-btn-outline h-auto inline-flex min-h-11 items-center justify-center rounded-lg border border-line bg-base-100 px-5 py-2.5 text-sm font-semibold text-base-content hover:bg-base-200 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
          >
            Create a free account
          </.link>
        </div>
        <button
          id={"selection-keep-reading-#{@id}"}
          type="button"
          data-selection-close
          class="daisy-btn daisy-btn-link h-auto mt-2 inline-flex min-h-11 items-center text-sm font-medium text-primary underline decoration-primary/30 underline-offset-4 hover:text-primary focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
        >
          Keep reading
        </button>
      </section>
      <div
        :if={@current_user && @context == :selection}
        class="mt-2 flex gap-2 text-xs text-muted-content"
      >
        <span data-selection-question-count class="hidden"></span>
        <span data-selection-comment-count class="hidden"></span>
      </div>
      <p
        :if={@highlight_only}
        data-selection-status
        role="status"
        aria-live="polite"
        class="mt-2 text-sm text-base-content"
      >
      </p>
      <div
        :if={@current_user || @context == :answer}
        class={@presentation == :modal && "mt-3 border-t border-line pt-3"}
      >
        <.live_component
          module={DialecticWeb.InquiryActionsComp}
          public?={@public?}
          id={"selection-inquiry-actions-#{@id}"}
          owner_id={@id}
          context={@context}
          simple_response?={@simple_response?}
          prompt_mode={@prompt_mode}
          graph_id={@graph_id}
          can_edit={@can_edit}
          current_user={@current_user}
          highlight_only={@highlight_only}
        />
      </div>
    </div>
    """
  end
end
