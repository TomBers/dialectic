defmodule DialecticWeb.PresentationComp do
  @moduledoc """
  LiveComponent that renders the presentation setup panel (slide picker /
  reorder list) as a right-side drawer.
  """
  use DialecticWeb, :live_component

  import DialecticWeb.GraphPresentation, only: [type_label: 1]
  alias DialecticWeb.Utils.NodeTitleHelper

  # ────────────────────────────────────────────────────────────────────
  # update/2
  # ────────────────────────────────────────────────────────────────────

  @impl true
  def update(assigns, socket) do
    mode = Map.get(assigns, :mode, :off)
    slides = Map.get(assigns, :slides, [])
    presentation_title = Map.get(assigns, :presentation_title, "")

    {:ok,
     assign(socket,
       id: assigns.id,
       mode: mode,
       slides: slides,
       presentation_title: presentation_title
     )}
  end

  # ────────────────────────────────────────────────────────────────────
  # render/1
  # ────────────────────────────────────────────────────────────────────

  @impl true
  def render(%{mode: :setup} = assigns) do
    ~H"""
    <div id={@id}>
      <%!-- Setup panel — rendered as a right-side drawer --%>
      <div class="flex flex-col h-full">
        <%!-- Header --%>
        <div class="flex items-center justify-between px-3 py-2 border-b border-line">
          <h3 class="text-sm font-semibold text-base-content">Presentation</h3>
          <button
            phx-click={
              Phoenix.LiveView.JS.dispatch("toggle-panel",
                to: "#graph-layout",
                detail: %{id: "presentation-drawer"}
              )
              |> Phoenix.LiveView.JS.push("close_presentation_setup")
            }
            class="daisy-btn daisy-btn-outline daisy-btn-sm inline-flex items-center justify-center w-8 h-8 rounded-md border border-line text-muted-content hover:bg-base-200"
            aria-label="Close setup"
            title="Close"
          >
            <.icon name="hero-x-mark" class="w-4 h-4" />
          </button>
        </div>

        <%!-- Presentation title --%>
        <div class="px-3 py-2 border-b border-line">
          <label
            for="presentation-title-input"
            class="block text-[10px] font-medium text-muted-content uppercase tracking-wide mb-1"
          >
            Title
          </label>
          <form
            id="presentation-title-form"
            phx-change="update_presentation_title"
            phx-submit="update_presentation_title"
          >
            <input
              type="text"
              name="title"
              id="presentation-title-input"
              value={@presentation_title}
              placeholder="e.g. What if people talked to plants?"
              maxlength="120"
              phx-debounce="300"
              autocomplete="off"
              class="daisy-input w-full px-2 py-1.5 text-sm font-medium text-base-content bg-base-200 border border-line rounded-md focus:outline-hidden focus:ring-2 focus:ring-accent focus:border-accent placeholder:text-muted-content placeholder:font-normal"
            />
          </form>
        </div>

        <%!-- Instructions --%>
        <div class="px-3 py-2 bg-accent/12 border-b border-accent/35">
          <p class="text-xs text-accent">
            <span class="hidden md:inline">Click boxes on the grid to add them as slides. Drag to reorder.</span>
            <span class="md:hidden">Present your saved slides here. Add slides using Grid on a larger screen.</span>
          </p>
        </div>

        <%!-- Slide list --%>
        <div class="flex-1 overflow-y-auto px-2 py-2">
          <%= if length(@slides) == 0 do %>
            <div class="flex flex-col items-center justify-center py-8 text-center">
              <div class="w-10 h-10 rounded-full bg-base-300 flex items-center justify-center mb-3">
                <.icon name="hero-presentation-chart-bar" class="w-5 h-5 text-muted-content" />
              </div>
              <p class="text-sm text-muted-content font-medium">No slides yet</p>
              <p class="text-xs text-muted-content mt-1">
                <span class="hidden md:inline">Click boxes on the grid to add them</span>
                <span class="md:hidden">Add slides using Grid on a larger screen.</span>
              </p>
            </div>
          <% else %>
            <ul id="presentation-slide-list" phx-hook="PresentationSetup" class="space-y-1">
              <%= for {slide, idx} <- Enum.with_index(@slides) do %>
                <li
                  id={"pres-slide-item-#{slide.id}"}
                  data-node-id={slide.id}
                  draggable="true"
                  class="group flex items-center gap-2 px-2 py-1.5 rounded-lg bg-base-100 border border-line hover:border-line hover:shadow-sm transition-all cursor-grab active:cursor-grabbing"
                >
                  <%!-- Drag handle --%>
                  <span class="text-muted-content group-hover:text-muted-content shrink-0">
                    <.icon name="hero-bars-3" class="w-3.5 h-3.5" />
                  </span>

                  <%!-- Slide number --%>
                  <span class={[
                    "shrink-0 w-5 h-5 rounded-full flex items-center justify-center text-[10px] font-bold",
                    slide_number_classes(slide.class)
                  ]}>
                    {idx + 1}
                  </span>

                  <%!-- Title --%>
                  <div class="flex-1 min-w-0">
                    <p class="text-xs font-medium text-base-content truncate">
                      {NodeTitleHelper.extract_node_title(slide, max_length: 40)}
                    </p>
                    <p class="text-[10px] text-muted-content">{type_label(slide.class)}</p>
                  </div>

                  <%!-- Remove button --%>
                  <button
                    phx-click="presentation_remove_slide"
                    phx-value-node-id={slide.id}
                    class="daisy-btn daisy-btn-ghost h-auto shrink-0 p-0.5 text-muted-content hover:text-error transition-colors opacity-0 group-hover:opacity-100"
                    aria-label="Remove slide"
                    title="Remove"
                  >
                    <.icon name="hero-x-mark" class="w-3.5 h-3.5" />
                  </button>
                </li>
              <% end %>
            </ul>
          <% end %>
        </div>

        <%!-- Footer actions --%>
        <div class="px-3 py-3 border-t border-line space-y-2">
          <button
            phx-click={
              Phoenix.LiveView.JS.dispatch("toggle-panel",
                to: "#graph-layout",
                detail: %{id: "presentation-drawer"}
              )
              |> Phoenix.LiveView.JS.push("start_presenting")
            }
            disabled={length(@slides) == 0}
            class={[
              "daisy-btn daisy-btn-ghost h-auto",
              "w-full inline-flex items-center justify-center gap-2 px-4 py-2 text-sm font-semibold rounded-lg transition-colors",
              if(length(@slides) > 0,
                do: "bg-accent text-accent-content hover:bg-accent shadow-sm",
                else: "bg-base-300 text-muted-content cursor-not-allowed"
              )
            ]}
          >
            <.icon name="hero-play" class="w-4 h-4" />
            Present ({length(@slides)} {if length(@slides) == 1, do: "slide", else: "slides"})
          </button>

          <%= if length(@slides) > 0 do %>
            <button
              phx-click="presentation_clear_slides"
              class="daisy-btn daisy-btn-ghost h-auto w-full inline-flex items-center justify-center gap-1.5 px-3 py-1.5 text-xs font-medium text-muted-content hover:text-error hover:bg-error/12 rounded-md transition-colors"
            >
              <.icon name="hero-trash" class="w-3.5 h-3.5" /> Clear all
            </button>
          <% end %>
        </div>
      </div>
    </div>
    """
  end

  # Catch-all for unexpected modes — renders nothing
  @impl true
  def render(assigns) do
    ~H"""
    <div id={@id}></div>
    """
  end

  # ────────────────────────────────────────────────────────────────────
  # Helpers
  # ────────────────────────────────────────────────────────────────────

  defp slide_number_classes(node_class) do
    case to_string(node_class) do
      "question" -> "bg-info/12 text-info"
      "thesis" -> "bg-success/12 text-success"
      "antithesis" -> "bg-error/12 text-error"
      "synthesis" -> "bg-accent/12 text-accent"
      "ideas" -> "bg-secondary/12 text-secondary"
      "origin" -> "bg-base-300 text-base-content"
      "user" -> "bg-primary/19 text-primary"
      _ -> "bg-base-300 text-muted-content"
    end
  end
end
