defmodule DialecticWeb.NewGridForm do
  use DialecticWeb, :live_component

  @moduledoc """
  LiveComponent that renders a simplified input form for starting new ideas.

  Assigns:
  - `id` (string, optional): DOM id for the form.
  - `form` (Phoenix.Component.Form, required): The form generated via `to_form/2` in the parent.
  - `placeholder` (string, optional): Placeholder text for the input.
  - `submit_label` (string, optional): Label for the submit button. Defaults to "Ask".
  """

  @impl true
  def update(assigns, socket) do
    {:ok,
     socket
     |> assign(assigns)
     |> assign_new(:placeholder, fn -> "Ask a question or name a topic" end)
     |> assign_new(:label, fn -> "Create a grid" end)
     |> assign_new(:context, fn -> nil end)
     |> assign_new(:busy, fn -> false end)
     |> assign_new(:resume_draft, fn -> false end)
     |> assign_new(:content_error, fn -> false end)
     |> assign_new(:selected_mode, fn -> "high_school" end)
     |> assign_new(:content, fn %{form: form} -> form[:content].value || "" end)}
  end

  @impl true
  def handle_event("restore_draft", %{"content" => content, "mode" => mode}, socket)
      when is_binary(content) and mode in ["high_school", "university", "expert"] do
    if socket.assigns.resume_draft do
      {:reply, %{restored: true},
       assign(socket, content: content, selected_mode: mode, content_error: false)}
    else
      {:reply, %{restored: false}, socket}
    end
  end

  def handle_event("restore_draft", _params, socket), do: {:reply, %{restored: false}, socket}

  @impl true
  def handle_event("update_content", %{"vertex" => params}, socket) do
    content = Map.get(params, "content", socket.assigns.content)

    {:noreply,
     assign(socket,
       content: content,
       content_error: socket.assigns.content_error && String.trim(content) == "",
       selected_mode: Map.get(params, "mode", socket.assigns.selected_mode)
     )}
  end

  @impl true
  def handle_event("submit_prompt", _params, %{assigns: %{busy: true}} = socket),
    do: {:noreply, socket}

  def handle_event("submit_prompt", %{"vertex" => params}, socket) do
    content = String.trim(params["content"] || "")
    mode = Map.get(params, "mode", socket.assigns.selected_mode)

    if content != "" do
      send(self(), {:submit_new_grid, content, mode})
    end

    {:noreply,
     assign(socket, content: content, selected_mode: mode, content_error: content == "")}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div id={@id <> "-panel"} class="w-full">
      <div class="flex flex-wrap items-center justify-between gap-x-4 gap-y-1">
        <h2
          id={@id <> "-title"}
          tabindex="-1"
          class="scroll-mt-16 font-serif text-2xl font-semibold tracking-tight"
        >
          {@label}
        </h2>
        <p id={@id <> "-context"} class="flex min-w-0 items-center gap-1.5 text-sm text-muted-content">
          <.icon name="hero-folder" class="size-4 shrink-0" />
          <span class="wrap-anywhere">{@context || "Save in My Learning"}</span>
        </p>
      </div>
      <p id={@id <> "-intro"} class="mt-2 max-w-prose text-sm leading-6 text-muted-content">
        You’ll get an AI answer. Ask a follow-up about the whole answer or select a passage to explore.
      </p>
      <.form
        for={@form}
        id={@id}
        aria-labelledby={@id <> "-title"}
        aria-describedby={@id <> "-intro " <> @id <> "-privacy"}
        aria-busy={to_string(@busy)}
        phx-submit="submit_prompt"
        phx-change="update_content"
        phx-target={@myself}
        phx-hook="NewGridDraft"
        data-resume-draft={to_string(@resume_draft)}
        data-selected-mode={@selected_mode}
        class="mt-4 space-y-4"
      >
        <div>
          <.input
            field={@form[:content]}
            id="new-idea-input"
            type="textarea"
            value={@content}
            label="Question or topic"
            placeholder={@placeholder}
            rows="3"
            required
            readonly={@busy}
            aria-invalid={if @content_error, do: "true"}
            aria-describedby={if @content_error, do: @id <> "-error"}
            autocomplete="off"
            class="daisy-textarea mt-1.5 block min-h-28 w-full scroll-mt-16 resize-y rounded-field bg-base-200 px-3 py-3 text-base leading-6 placeholder:text-muted-content focus:outline-2 focus:outline-offset-2 focus:outline-primary"
          />
          <p :if={@content_error} id={@id <> "-error"} role="alert" class="mt-2 text-sm text-error">
            Enter a question or topic to start your grid.
          </p>
        </div>
        <fieldset
          id={@id <> "-answer-level"}
          data-prompt-mode={@selected_mode}
          disabled={@busy}
          class="min-w-0"
        >
          <legend class="text-sm font-semibold leading-6">Answer level</legend>
          <div class="mt-1.5 grid gap-2 sm:grid-cols-3">
            <label
              :for={level <- DialecticWeb.WorkspaceBarComp.answer_levels()}
              for={@id <> "-answer-level-" <> level.mode}
              class="flex min-h-11 cursor-pointer items-center gap-2.5 rounded-field border border-line px-3 py-2.5 hover:border-strong-line has-checked:border-primary/65 has-checked:bg-primary/5 has-focus-visible:outline-2 has-focus-visible:outline-offset-2 has-focus-visible:outline-primary sm:items-start"
            >
              <input
                type="radio"
                id={@id <> "-answer-level-" <> level.mode}
                name={@form[:mode].name}
                value={level.mode}
                checked={@selected_mode == level.mode}
                class="size-4 shrink-0 appearance-auto bg-transparent bg-none accent-primary focus:shadow-none sm:mt-0.5"
              />
              <span>
                <span class="block text-sm font-semibold">{level.label}</span>
                <span class="mt-0.5 block text-xs leading-4 text-muted-content">{level.description}</span>
              </span>
            </label>
          </div>
        </fieldset>
        <div class="flex flex-col gap-3 border-t border-line pt-4 sm:flex-row sm:items-center sm:justify-between">
          <p
            id={@id <> "-privacy"}
            class="flex items-start gap-1.5 text-sm leading-5 text-muted-content"
          >
            <.icon name="hero-lock-closed" class="mt-0.5 size-4 shrink-0" />
            Only you can access it until you share it.
          </p>
          <button
            id="new-idea-create-submit"
            type="submit"
            disabled={@busy}
            phx-disable-with="Creating your grid…"
            data-analytics-event="grid_creation_requested"
            data-analytics-location="my_learning"
            class="daisy-btn daisy-btn-primary min-h-11 shrink-0 px-5 text-sm font-semibold disabled:cursor-wait"
          >
            <%= if @busy do %>
              <span
                class="daisy-loading daisy-loading-spinner daisy-loading-sm motion-reduce:hidden"
                aria-hidden="true"
              ></span> Creating your grid…
            <% else %>
              Create a grid <.icon name="hero-arrow-right" class="size-4" />
            <% end %>
          </button>
        </div>
      </.form>
      <p role="status" class="sr-only">
        <span :if={@busy} id={@id <> "-progress"}>Creating your grid…</span>
      </p>
    </div>
    """
  end
end
