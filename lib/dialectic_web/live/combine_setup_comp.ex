defmodule DialecticWeb.CombineSetupComp do
  @moduledoc """
  LiveComponent that renders the combine setup panel where users can
  select two nodes to synthesize.
  """
  use DialecticWeb, :live_component

  alias DialecticWeb.Utils.NodeTitleHelper

  @impl true
  def update(assigns, socket) do
    mode = Map.get(assigns, :mode, :off)
    selected_nodes = Map.get(assigns, :selected_nodes, [])

    {:ok,
     assign(socket,
       id: assigns.id,
       mode: mode,
       selected_nodes: selected_nodes
     )}
  end

  @impl true
  def render(%{mode: :setup} = assigns) do
    ~H"""
    <div id={@id}>
      <%!-- Setup panel — rendered as a right-side drawer --%>
      <div class="flex flex-col h-full">
        <%!-- Header --%>
        <div class="flex items-center justify-between px-3 py-2 border-b border-line">
          <h3 class="text-sm font-semibold text-base-content">Combine ideas</h3>
          <button
            phx-click={
              Phoenix.LiveView.JS.dispatch("toggle-panel",
                to: "#graph-layout",
                detail: %{id: "combine-drawer"}
              )
              |> Phoenix.LiveView.JS.push("close_combine_setup")
            }
            class="daisy-btn daisy-btn-outline daisy-btn-sm inline-flex items-center justify-center w-8 h-8 rounded-md border border-line text-muted-content hover:bg-base-200"
            aria-label="Close combine setup"
            title="Close"
          >
            <.icon name="hero-x-mark" class="w-4 h-4" />
          </button>
        </div>

        <%!-- Instructions --%>
        <div class="px-3 py-2 bg-accent/12 border-b border-accent/35">
          <p class="hidden text-xs text-accent md:block">
            Click two boxes on the grid to create a synthesis between them.
          </p>
          <p class="text-xs text-accent md:hidden">
            Search for another idea to connect with this response.
          </p>
        </div>

        <%!-- Selected nodes display --%>
        <div class="flex-1 overflow-y-auto px-3 py-3">
          <%= if length(@selected_nodes) == 0 do %>
            <div class="flex flex-col items-center justify-center py-8 text-center">
              <div class="mb-3 flex h-10 w-10 items-center justify-center rounded-full bg-accent/12">
                <.icon name="hero-arrows-pointing-in" class="h-5 w-5 text-accent" />
              </div>
              <p class="text-sm text-muted-content font-medium">No ideas selected</p>
              <p class="text-xs text-muted-content mt-1">Click ideas on the grid to select them</p>
            </div>
          <% else %>
            <div class="space-y-3">
              <div class="text-xs font-medium text-muted-content uppercase tracking-wide mb-2">
                Selected Ideas ({length(@selected_nodes)}/2)
              </div>

              <%= for {node, idx} <- Enum.with_index(@selected_nodes) do %>
                <div class="group flex items-start gap-2 px-3 py-2 rounded-lg bg-base-100 border-2 border-accent/35 hover:border-accent/35 hover:shadow-sm transition-all">
                  <%!-- Node number --%>
                  <span class={[
                    "shrink-0 w-6 h-6 rounded-full flex items-center justify-center text-xs font-bold",
                    node_number_classes(idx)
                  ]}>
                    {idx + 1}
                  </span>

                  <%!-- Node info --%>
                  <div class="flex-1 min-w-0">
                    <p class="text-xs font-medium text-base-content mb-0.5">
                      {NodeTitleHelper.extract_node_title(node, max_length: 50)}
                    </p>
                    <p class="text-[10px] text-muted-content">{type_label(node.class)}</p>
                  </div>

                  <%!-- Remove button --%>
                  <button
                    phx-click="combine_deselect_node"
                    phx-value-node-id={node.id}
                    class="daisy-btn daisy-btn-ghost h-auto shrink-0 p-0.5 text-muted-content hover:text-error transition-colors opacity-0 group-hover:opacity-100"
                    aria-label="Remove node"
                    title="Remove"
                  >
                    <.icon name="hero-x-mark" class="w-4 h-4" />
                  </button>
                </div>
              <% end %>
            </div>
          <% end %>
        </div>

        <%!-- Footer actions --%>
        <div class="px-3 py-3 border-t border-line space-y-2">
          <button
            phx-click={
              Phoenix.LiveView.JS.dispatch("toggle-panel",
                to: "#graph-layout",
                detail: %{id: "combine-drawer"}
              )
              |> Phoenix.LiveView.JS.push("execute_combine")
            }
            disabled={length(@selected_nodes) != 2}
            class={[
              "daisy-btn daisy-btn-ghost h-auto",
              "w-full inline-flex items-center justify-center gap-2 px-4 py-2 text-sm font-semibold rounded-lg transition-colors",
              if(length(@selected_nodes) == 2,
                do: "bg-accent text-accent-content hover:bg-accent shadow-sm",
                else: "bg-base-300 text-muted-content cursor-not-allowed"
              )
            ]}
          >
            <.icon name="hero-arrows-pointing-in" class="h-4 w-4" />
            <%= if length(@selected_nodes) == 2 do %>
              Create Synthesis
            <% else %>
              Select 2 ideas to combine
            <% end %>
          </button>

          <%= if length(@selected_nodes) > 0 do %>
            <button
              phx-click="combine_clear_selection"
              class="daisy-btn daisy-btn-ghost h-auto w-full inline-flex items-center justify-center gap-1.5 px-3 py-1.5 text-xs font-medium text-muted-content hover:text-error hover:bg-error/12 rounded-md transition-colors"
            >
              <.icon name="hero-trash" class="w-3.5 h-3.5" /> Clear selection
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

  defp node_number_classes(idx) do
    case idx do
      0 -> "bg-accent/12 text-accent"
      1 -> "bg-accent/12 text-accent"
      _ -> "bg-base-300 text-muted-content"
    end
  end

  defp type_label(node_class) do
    case to_string(node_class) do
      "question" -> "Question"
      "thesis" -> "Thesis"
      "antithesis" -> "Counterargument"
      "synthesis" -> "Synthesis"
      "ideas" -> "Related Ideas"
      "origin" -> "Stream"
      "user" -> "Comment"
      "answer" -> "Response"
      "learning_plan" -> "Learning Plan"
      "explain" -> "Explanation"
      other -> String.capitalize(other)
    end
  end
end
