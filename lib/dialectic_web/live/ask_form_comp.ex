defmodule DialecticWeb.AskFormComp do
  use DialecticWeb, :live_component
  import DialecticWeb.KeyboardComponents
  alias DialecticWeb.Utils.NodeTitleHelper

  @moduledoc """
  LiveComponent that renders the bottom ask/comment form used by GraphLive.

  Instead of a modal toggle between Ask and Comment modes, this component
  renders two submit buttons side-by-side — "Ask" (AI responds) and "Post"
  (no AI). The user types once and picks the action at submit time.

  When "Post" is clicked, a hidden `submit_action=post` param is included
  in the form data so the parent LiveView can route to the correct handler.

  Assigns:
  - `id` (string, optional): DOM id for the form. Defaults to `"ask-form"`.
  - `form` (Phoenix.Component.Form, required): The form generated via `to_form/2` in the parent.
  - `ask_question` (boolean, optional): Legacy assign, accepted but ignored. Kept for caller compatibility.
  - `graph_id` (string | nil, optional): Used to tailor the placeholder and hint for the empty graph state.
  - `submit_event` (string, optional): Overrides the default submit event. Defaults to `"reply-and-answer"`.
  - `input_id` (string, optional): DOM id for the text input. Defaults to `"global-chat-input"`.
  - `placeholder` (string, optional): Placeholder text for the input.
  - `show_hint` (boolean, optional): When true and `graph_id` is nil, show a hint above the input. Defaults to `true`.
  - `prompt_mode` (string, optional): Current AI mode ("structured" or "creative"). Used for display only.
  - `node` (map | nil, optional): The currently active node. Used to display current node indicator.
  """

  @impl true
  def update(assigns, socket) do
    socket =
      socket
      |> assign(assigns)
      |> assign_new(:id, fn -> "ask-form" end)
      |> assign_new(:ask_question, fn -> true end)
      |> assign_new(:graph_id, fn -> nil end)
      |> assign_new(:submit_event, fn -> nil end)
      |> assign_new(:input_id, fn -> "global-chat-input" end)
      |> assign_new(:public?, fn -> false end)
      |> assign_new(:show_hint, fn -> true end)
      |> assign_new(:prompt_mode, fn -> "structured" end)
      |> assign_new(:node, fn -> nil end)
      |> assign_new(:context, fn -> :node end)
      |> assign_new(:guided_learning?, fn -> true end)
      |> assign_new(:current_user, fn -> nil end)
      |> assign_new(:show_context, fn -> true end)
      |> assign_new(:embedded, fn -> false end)
      |> assign_new(:show_tools, fn -> false end)
      |> assign_new(:tools_open, fn -> false end)
      |> assign_new(:tools_target, fn -> nil end)
      |> assign_new(:tools_button_id, fn -> nil end)
      |> assign_new(:tools_menu_id, fn -> nil end)
      |> assign_new(:inner_block, fn -> [] end)
      |> assign_new(:quick_actions, fn -> [] end)
      |> assign_new(:primary_actions, fn -> [] end)
      |> assign_new(:query_origin, fn -> nil end)
      |> assign_new(:disabled, fn -> false end)
      |> then(fn s ->
        cond do
          Map.has_key?(assigns, :placeholder) and not is_nil(assigns[:placeholder]) ->
            assign(s, :placeholder, assigns[:placeholder])

          s.assigns.disabled ->
            assign(s, :placeholder, "Choose an existing response to continue the grid...")

          true ->
            assign(s, :placeholder, "Ask a question or share a thought…")
        end
      end)

    {:ok, socket}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="w-full min-w-0" data-role="ask-form-container">
      <.form
        for={@form}
        phx-submit={if(@context == :node, do: @submit_event || "reply-and-answer")}
        phx-change={if(@context == :node, do: "validate_inquiry")}
        data-selection-input-form={@context in [:selection, :answer]}
        data-composer-context={@context}
        id={@id}
        class="inquiry-form group/shortcuts w-full min-w-0"
        aria-label={
          if(@context == :selection,
            do: "Respond to the selected passage",
            else: "Ask a question or post a thought"
          )
        }
        aria-disabled={@disabled}
        phx-hook="AskFormShortcuts"
      >
        <input
          :if={@query_origin}
          id={"#{@id}-query-origin"}
          type="hidden"
          name="query_origin"
          value={@query_origin}
        />
        <div
          :if={@show_context && @node && @node.id}
          id={"#{@id}-context"}
          class="mb-2 rounded-lg bg-base-200 px-3 py-2 text-xs leading-5 text-muted-content"
        >
          <span class="block font-semibold text-base-content">Responding to</span>
          <p class="break-words">{NodeTitleHelper.extract_node_title(@node, max_length: 180)}</p>
        </div>

        <div
          id={"#{@id}-primary-actions"}
          class="min-w-0 rounded-xl border border-strong-line bg-base-100 p-3 focus-within:border-primary focus-within:ring-2 focus-within:ring-primary/20"
        >
          <p
            :if={@current_user && !@disabled}
            id={"#{@id}-sharing-hint"}
            class="mb-2 flex items-start gap-1.5 text-xs leading-5 text-muted-content"
          >
            <.icon
              name={if(@public?, do: "hero-globe-alt", else: "hero-lock-closed")}
              class="mt-0.5 size-4 shrink-0"
            />
            {if(@public?,
              do: "Questions, AI answers and thoughts are public.",
              else: "Questions, AI answers and thoughts are visible to everyone with access."
            )}
          </p>
          <p :if={@context == :node} data-thought-hint role="status" class="mb-1 text-sm font-medium">
            Write your thought, then choose Post thought to add it to this conversation.
          </p>
          <.input
            field={@form[:content]}
            phx-mounted={
              if(@context == :node && @node && @node.class == "question" && @node.id != "1",
                do: JS.focus()
              )
            }
            id={@input_id}
            type="textarea"
            aria-label="Your thought or question"
            aria-describedby={if(@current_user && !@disabled, do: "#{@id}-sharing-hint")}
            data-selection-input={@context in [:selection, :answer]}
            rows="2"
            placeholder={@placeholder}
            phx-hook="AutoExpandTextarea"
            phx-debounce="300"
            disabled={@disabled}
            class={
              Enum.join(
                [
                  "daisy-textarea box-border min-h-[4.5rem] w-full resize-none border-0 bg-transparent px-1 py-2 text-base text-base-content placeholder:text-muted-content focus:outline-hidden focus:ring-0",
                  if(@disabled, do: "cursor-not-allowed bg-base-300 text-muted-content", else: "")
                ],
                " "
              )
            }
          />
          <div
            :if={@embedded && !@disabled && @guided_learning? && @current_user}
            id={"#{@id}-learning-options"}
            class="mt-2 flex items-center gap-1 rounded-lg border border-line bg-base-200/60 px-2 py-1.5 transition-colors has-checked:border-primary/50 has-checked:bg-primary/5"
          >
            <div id={"#{@id}-learning-heading"} class="min-w-0 flex-1">
              <.input
                type="checkbox"
                id={"#{@id}-guided-learning"}
                name="guided_learning"
                value={Map.get(@form.params, "guided_learning", false)}
                variant="learning_plan"
                label="Guide my thinking"
                description="Get a learning plan with key questions to explore."
              />
            </div>
            <.tool_link
              id={"#{@id}-learning-help"}
              tool="learning_plan"
              new_tab
              title="How learning plans work"
              class="inline-flex size-10 shrink-0 items-center justify-center text-muted-content hover:text-primary"
            >
              <.icon name="hero-question-mark-circle" class="size-4" />
              <span class="sr-only">How learning plans work</span>
            </.tool_link>
          </div>
          <div
            id={"#{@id}-response-actions"}
            class={[
              "mt-3 gap-2",
              if(@context == :selection,
                do: "grid grid-cols-1 items-start sm:grid-cols-2",
                else: "flex flex-wrap items-stretch"
              )
            ]}
          >
            <div class={[
              if(@context == :selection,
                do: "flex min-w-0 flex-wrap items-stretch gap-1.5",
                else: "contents"
              )
            ]}>
              <button
                id={"#{@id}-ask"}
                data-shortcut-action="ask"
                data-selection-input-submit={@context in [:selection, :answer]}
                data-selection-submit-action={
                  if(@context in [:selection, :answer], do: "ask_question")
                }
                aria-keyshortcuts="Control+Enter Meta+Enter"
                phx-disable-with="Asking AI…"
                type="submit"
                disabled={@disabled}
                class={[
                  "daisy-btn daisy-btn-ghost h-auto",
                  "inline-flex min-h-11 min-w-28 items-center justify-center gap-2 rounded-lg bg-primary px-5 text-sm font-semibold text-primary-content hover:bg-primary focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary disabled:cursor-not-allowed disabled:opacity-50",
                  @context == :selection && "flex-1"
                ]}
                title={
                  if(@disabled,
                    do: "Choose an existing response to continue",
                    else: "Ask and get an AI response"
                  )
                }
              >
                <span data-ask-label>Ask AI</span><.shortcut_keycap dark />
              </button>
              <DialecticWeb.WorkspaceBarComp.answer_level_dropdown
                :if={@graph_id && !@disabled}
                id={@id <> "-answer-level"}
                prompt_mode={@prompt_mode}
                current_user={@current_user}
              />
            </div>
            <button
              id={"#{@id}-comment"}
              type="submit"
              data-shortcut-action="comment"
              data-selection-input-submit={@context in [:selection, :answer]}
              data-selection-submit-action={if(@context in [:selection, :answer], do: "comment")}
              aria-keyshortcuts="Control+Shift+Enter Meta+Shift+Enter"
              name="submit_action"
              value="post"
              phx-disable-with="Posting…"
              disabled={@disabled || DialecticWeb.GraphHelpers.origin_node?(@node)}
              class="daisy-btn daisy-btn-outline h-auto inline-flex min-h-11 items-center justify-center gap-2 rounded-lg border border-strong-line bg-base-100 px-3 text-sm font-semibold text-base-content hover:bg-base-300 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary disabled:cursor-not-allowed disabled:opacity-50"
              title="Post your thought to the shared discussion"
            >
              <span>Post thought</span><.shortcut_keycap shift />
            </button>
          </div>
          <div
            :if={@context == :selection}
            id={"#{@id}-passage-actions"}
            role="group"
            aria-labelledby={"#{@id}-passage-actions-label"}
            class="mt-3 grid grid-cols-2 gap-2 border-t border-line pt-3 [&_button]:w-full [&_kbd]:hidden sm:[&_kbd]:inline-flex"
          >
            <p
              id={"#{@id}-passage-actions-label"}
              class="col-span-2 text-xs font-medium text-muted-content"
            >
              Use selected passage
            </p>
            {render_slot(@primary_actions)}
          </div>

          <p
            :if={@context in [:selection, :answer]}
            id={"#{@id}-status"}
            data-selection-status
            role="status"
            aria-live="polite"
            class="mt-2 px-1 text-sm text-base-content empty:hidden"
          >
          </p>
        </div>

        <p
          :if={!@current_user && @context in [:node, :answer]}
          id={"#{@id}-guest-access"}
          class="mt-3 text-xs leading-5 text-muted-content"
        >
          Reading is available without an account.
          <.link
            href={~p"/users/log_in"}
            class="font-semibold text-primary underline underline-offset-2"
          >Log in</.link>
          or
          <.link
            href={~p"/users/register"}
            class="font-semibold text-primary underline underline-offset-2"
          >create an account</.link>
          to ask questions, post thoughts, save bookmarks and highlight passages.
        </p>

        <section
          :if={@show_tools}
          id={"#{@id}-thinking-tools"}
          aria-labelledby={"#{@id}-tools-heading"}
          class="mt-4 min-w-0"
        >
          <div class="flex flex-wrap items-center justify-between gap-x-3">
            <h3
              id={"#{@id}-tools-heading"}
              class="flex items-center gap-2 text-sm font-semibold text-base-content"
            >
              <.icon name="hero-light-bulb" class="size-5 text-primary" /> Thinking tools
            </h3>
            <.tool_link
              id={"#{@id}-thinking-tools-guide"}
              new_tab
              class="inline-flex min-h-8 items-center gap-1 text-xs text-muted-content hover:text-primary"
            >
              How they work <.icon name="hero-arrow-top-right-on-square" class="size-3.5" />
            </.tool_link>
          </div>
          <p id={"#{@id}-tools-hint"} class="mb-2 text-xs leading-5 text-muted-content">
            {if(@context == :selection, do: "Explore this passage", else: "Explore this idea")} without typing a question. {if(
              @public?,
              do: "Results are public.",
              else: "Everyone with access can see the results."
            )}
          </p>
          <div
            id={"#{@id}-tools-toolbar"}
            role="group"
            aria-labelledby={"#{@id}-tools-heading"}
            aria-describedby={"#{@id}-tools-hint"}
            class={["inquiry-quick-tools", @context == :selection && "inquiry-passage-tools"]}
          >
            {render_slot(@quick_actions)}
            <div id={"#{@id}-more-tools-row"} class="flex min-w-0">
              <button
                id={@tools_button_id}
                type="button"
                phx-click={if(@context == :node, do: "toggle_advanced_tools")}
                data-selection-advanced-toggle={@context in [:selection, :answer]}
                data-reader-shortcut="t"
                data-reader-shortcut-modifier="none"
                aria-keyshortcuts="T"
                phx-target={@tools_target}
                aria-expanded={to_string(@tools_open)}
                aria-controls={@tools_menu_id}
                class="daisy-btn daisy-btn-ghost group/more h-auto min-h-12 w-full gap-1.5 whitespace-normal rounded-lg border border-line px-2 py-1.5 text-[13px] font-medium text-primary hover:bg-base-200 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary aria-expanded:bg-base-200"
              >
                <span data-tools-closed class={[@tools_open && "hidden"]}>More tools</span>
                <span data-tools-open class={[!@tools_open && "hidden"]}>Fewer tools</span>
                <.shortcut_keycap key="T" modifier="none" quiet />
                <.icon
                  name="hero-chevron-down"
                  class="size-3.5 shrink-0 group-aria-expanded/more:rotate-180"
                />
              </button>
            </div>
          </div>
          <div
            id={@tools_menu_id}
            role="group"
            aria-label="Critical thinking tools"
            phx-hook={if(@context == :node, do: "ToolsMenu")}
            phx-update={if(@context in [:selection, :answer], do: "ignore")}
            hidden={@context in [:selection, :answer] || !@tools_open}
            data-open={to_string(@tools_open)}
            data-selection-advanced-tools={@context in [:selection, :answer]}
            data-thinking-tools-panel
            data-trigger-id={@tools_button_id}
            phx-target={@tools_target}
            class="min-w-0 pt-3"
          >
            {render_slot(@inner_block)}
            <button
              id={"#{@tools_menu_id}-done"}
              type="button"
              data-tools-close
              class="daisy-btn daisy-btn-ghost h-auto mt-3 inline-flex min-h-11 items-center gap-2 rounded-lg px-2 text-xs font-semibold text-primary"
            ><.icon name="hero-chevron-up" class="h-4 w-4" />Fewer tools</button>
          </div>
        </section>
      </.form>
    </div>
    """
  end
end
