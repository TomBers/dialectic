defmodule DialecticWeb.GraphNavPanelComp do
  use DialecticWeb, :live_component

  @impl true
  def render(assigns) do
    assigns = assign_new(assigns, :section, fn -> :views end)

    ~H"""
    <div
      phx-hook={if @section == :views, do: "ViewMode", else: nil}
      id={"view-panel-#{@id}"}
      class="h-full"
    >
      <div class="space-y-4">
        <%= if @section == :views do %>
          <%!-- Reading Settings --%>
          <div class="space-y-3">
            <div class="text-[11px] font-medium text-muted-content uppercase tracking-wide">
              Reading
            </div>
            <div class="space-y-2.5">
              <div class="flex items-center justify-between gap-3">
                <span class="text-xs text-base-content">Density</span>
                <div
                  class="inline-flex items-center rounded-lg bg-base-300 p-0.5"
                  role="group"
                  aria-label="Reading density"
                >
                  <%= for {value, label} <- [{"compact", "Compact"}, {"comfortable", "Comfortable"}, {"large", "Large"}] do %>
                    <button
                      type="button"
                      phx-click={
                        JS.dispatch("set-reading-density",
                          to: "#graph-layout",
                          detail: %{value: value}
                        )
                      }
                      data-reading-density-option={value}
                      class="daisy-btn daisy-btn-ghost h-auto reading-density-btn inline-flex items-center justify-center rounded-md px-2.5 py-1.5 text-[11px] font-medium text-muted-content hover:text-base-content transition-colors"
                      aria-label={"Set reading density to #{label}"}
                      aria-pressed={if value == "comfortable", do: "true", else: "false"}
                    >
                      {label}
                    </button>
                  <% end %>
                </div>
              </div>
              <div class="flex items-center justify-between gap-3">
                <span class="text-xs text-base-content">Font</span>
                <div
                  class="inline-flex items-center rounded-lg bg-base-300 p-0.5"
                  role="group"
                  aria-label="Reading font"
                >
                  <%= for {value, label} <- [{"sans", "Sans"}, {"serif", "Serif"}] do %>
                    <button
                      type="button"
                      phx-click={
                        JS.dispatch("set-reading-font",
                          to: "#graph-layout",
                          detail: %{value: value}
                        )
                      }
                      data-reading-font-option={value}
                      class="daisy-btn daisy-btn-ghost h-auto reading-font-btn inline-flex items-center justify-center rounded-md px-2.5 py-1.5 text-[11px] font-medium text-muted-content hover:text-base-content transition-colors"
                      aria-label={"Set reading font to #{label}"}
                      aria-pressed={if value == "sans", do: "true", else: "false"}
                    >
                      {label}
                    </button>
                  <% end %>
                </div>
              </div>
            </div>
          </div>

          <%!-- View Mode --%>
          <div class="space-y-3 pt-3 border-t border-line">
            <div class="text-[11px] font-medium text-muted-content uppercase tracking-wide">
              View Mode
            </div>
            <label class="flex items-center justify-between cursor-pointer">
              <span class="text-xs text-base-content">Layout</span>
              <div class="flex items-center gap-2">
                <span class="text-[11px] text-muted-content">Spaced</span>
                <div class="relative">
                  <input
                    type="checkbox"
                    class="sr-only"
                    data-view-mode-toggle="toggle"
                    aria-label="Toggle view mode"
                  />
                  <div class="w-9 h-5 bg-strong-line rounded-full transition"></div>
                  <div class="absolute left-0.5 top-0.5 w-4 h-4 bg-base-100 rounded-full shadow transition transform">
                  </div>
                </div>
                <span class="text-[11px] text-muted-content">Compact</span>
              </div>
            </label>
          </div>

          <%!-- Grid Direction --%>
          <div class="space-y-3 pt-3 border-t border-line">
            <div class="text-[11px] font-medium text-muted-content uppercase tracking-wide">
              Grid Direction
            </div>
            <div class="grid grid-cols-2 gap-1.5" role="group" aria-label="Grid direction options">
              <button
                type="button"
                data-graph-direction-option="TB"
                class="daisy-btn daisy-btn-outline h-auto direction-btn inline-flex items-center justify-center rounded-lg border border-line bg-base-100 px-2 py-2 text-xs font-medium text-base-content hover:bg-base-200 transition-colors"
              >
                Top ↓ Bottom
              </button>
              <button
                type="button"
                data-graph-direction-option="BT"
                class="daisy-btn daisy-btn-outline h-auto direction-btn inline-flex items-center justify-center rounded-lg border border-line bg-base-100 px-2 py-2 text-xs font-medium text-base-content hover:bg-base-200 transition-colors"
              >
                Bottom ↑ Top
              </button>
              <button
                type="button"
                data-graph-direction-option="LR"
                class="daisy-btn daisy-btn-outline h-auto direction-btn inline-flex items-center justify-center rounded-lg border border-line bg-base-100 px-2 py-2 text-xs font-medium text-base-content hover:bg-base-200 transition-colors"
              >
                Left → Right
              </button>
              <button
                type="button"
                data-graph-direction-option="RL"
                class="daisy-btn daisy-btn-outline h-auto direction-btn inline-flex items-center justify-center rounded-lg border border-line bg-base-100 px-2 py-2 text-xs font-medium text-base-content hover:bg-base-200 transition-colors"
              >
                Right ← Left
              </button>
            </div>
            <p class="text-[10px] text-muted-content">
              Also updates arrow-key navigation semantics.
            </p>
          </div>
        <% else %>
          <%!-- Node Colors Reference --%>
          <div class="space-y-3">
            <div class="text-[11px] font-medium text-muted-content uppercase tracking-wide">
              Node Colors
            </div>
            <div class="grid grid-cols-2 gap-2.5">
              <div class="flex items-start gap-2">
                <div class={"w-3 h-3 rounded-full flex-shrink-0 mt-0.5 ring-2 ring-offset-1 " <> DialecticWeb.ColUtils.dot_class("user") <> " ring-info/30"}>
                </div>
                <div class="flex-1 min-w-0">
                  <div class="text-xs font-medium text-base-content">
                    {DialecticWeb.ColUtils.node_type_label("user")}
                  </div>
                  <div class="text-[10px] text-muted-content leading-tight">Your questions</div>
                </div>
              </div>
              <div class="flex items-start gap-2">
                <div class={"w-3 h-3 rounded-full flex-shrink-0 mt-0.5 ring-2 ring-offset-1 " <> DialecticWeb.ColUtils.dot_class("answer") <> " ring-strong-line/30"}>
                </div>
                <div class="flex-1 min-w-0">
                  <div class="text-xs font-medium text-base-content">
                    {DialecticWeb.ColUtils.node_type_label("answer")}
                  </div>
                  <div class="text-[10px] text-muted-content leading-tight">AI responses</div>
                </div>
              </div>
              <div class="flex items-start gap-2">
                <div class={"w-3 h-3 rounded-full flex-shrink-0 mt-0.5 ring-2 ring-offset-1 " <> DialecticWeb.ColUtils.dot_class("learning_plan") <> " ring-accent/30"}>
                </div>
                <div class="flex-1 min-w-0">
                  <div class="text-xs font-medium text-base-content">
                    {DialecticWeb.ColUtils.node_type_label("learning_plan")}
                  </div>
                  <div class="text-[10px] text-muted-content leading-tight">
                    Interactive next steps
                  </div>
                </div>
              </div>
              <div class="flex items-start gap-2">
                <div class={"w-3 h-3 rounded-full flex-shrink-0 mt-0.5 ring-2 ring-offset-1 " <> DialecticWeb.ColUtils.dot_class("thesis") <> " ring-primary/30"}>
                </div>
                <div class="flex-1 min-w-0">
                  <div class="text-xs font-medium text-base-content">
                    {DialecticWeb.ColUtils.node_type_label("thesis")}
                  </div>
                  <div class="text-[10px] text-muted-content leading-tight">Supporting points</div>
                </div>
              </div>
              <div class="flex items-start gap-2">
                <div class={"w-3 h-3 rounded-full flex-shrink-0 mt-0.5 ring-2 ring-offset-1 " <> DialecticWeb.ColUtils.dot_class("antithesis") <> " ring-error/30"}>
                </div>
                <div class="flex-1 min-w-0">
                  <div class="text-xs font-medium text-base-content">
                    {DialecticWeb.ColUtils.node_type_label("antithesis")}
                  </div>
                  <div class="text-[10px] text-muted-content leading-tight">Counterpoints</div>
                </div>
              </div>
              <div class="flex items-start gap-2">
                <div class={"w-3 h-3 rounded-full flex-shrink-0 mt-0.5 ring-2 ring-offset-1 " <> DialecticWeb.ColUtils.dot_class("synthesis") <> " ring-accent/30"}>
                </div>
                <div class="flex-1 min-w-0">
                  <div class="text-xs font-medium text-base-content">
                    {DialecticWeb.ColUtils.node_type_label("synthesis")}
                  </div>
                  <div class="text-[10px] text-muted-content leading-tight">Balanced views</div>
                </div>
              </div>
              <div class="flex items-start gap-2">
                <div class={"w-3 h-3 rounded-full flex-shrink-0 mt-0.5 ring-2 ring-offset-1 " <> DialecticWeb.ColUtils.dot_class("ideas") <> " ring-warning/30"}>
                </div>
                <div class="flex-1 min-w-0">
                  <div class="text-xs font-medium text-base-content">
                    {DialecticWeb.ColUtils.node_type_label("ideas")}
                  </div>
                  <div class="text-[10px] text-muted-content leading-tight">Related concepts</div>
                </div>
              </div>
            </div>
          </div>

          <%!-- Keyboard Shortcuts --%>
          <div class="pt-3 border-t border-line space-y-3">
            <div class="text-[11px] font-medium text-muted-content uppercase tracking-wide">
              Keyboard Shortcuts
            </div>
            <div class="space-y-1.5">
              <div class="flex items-center justify-between py-1">
                <span class="text-xs text-muted-content">Pan graph</span>
                <kbd class="px-2 py-1 bg-base-300 border border-line rounded-md text-[10px] font-mono text-muted-content">
                  Space + Drag
                </kbd>
              </div>
              <div class="flex items-center justify-between py-1">
                <span class="text-xs text-muted-content">Zoom</span>
                <kbd class="px-2 py-1 bg-base-300 border border-line rounded-md text-[10px] font-mono text-muted-content">
                  ⌘/Ctrl + Scroll
                </kbd>
              </div>
              <div class="flex items-center justify-between py-1">
                <span class="text-xs text-muted-content">Scroll pan</span>
                <kbd class="px-2 py-1 bg-base-300 border border-line rounded-md text-[10px] font-mono text-muted-content">
                  Scroll
                </kbd>
              </div>
              <div class="flex items-center justify-between py-1">
                <span class="text-xs text-muted-content">Parent/child</span>
                <kbd class="px-2 py-1 bg-base-300 border border-line rounded-md text-[10px] font-mono text-muted-content">
                  ↑ / ↓
                </kbd>
              </div>
              <div class="flex items-center justify-between py-1">
                <span class="text-xs text-muted-content">Prev/next</span>
                <kbd class="px-2 py-1 bg-base-300 border border-line rounded-md text-[10px] font-mono text-muted-content">
                  ← / →
                </kbd>
              </div>
              <div class="flex items-center justify-between py-1">
                <span class="text-xs text-muted-content">Expand children</span>
                <kbd class="px-2 py-1 bg-base-300 border border-line rounded-md text-[10px] font-mono text-muted-content">
                  E
                </kbd>
              </div>
              <div class="flex items-center justify-between py-1">
                <span class="text-xs text-muted-content">Collapse children</span>
                <kbd class="px-2 py-1 bg-base-300 border border-line rounded-md text-[10px] font-mono text-muted-content">
                  C
                </kbd>
              </div>
              <div class="flex items-center justify-between py-1">
                <span class="text-xs text-muted-content">Open node</span>
                <kbd class="px-2 py-1 bg-base-300 border border-line rounded-md text-[10px] font-mono text-muted-content">
                  Enter
                </kbd>
              </div>
            </div>
          </div>
        <% end %>
      </div>
    </div>
    """
  end
end
