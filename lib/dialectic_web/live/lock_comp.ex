defmodule DialecticWeb.LockComp do
  use DialecticWeb, :live_component

  def update(assigns, socket) do
    {:ok, socket |> assign(assigns)}
  end

  def render(assigns) do
    ~H"""
    <div class="space-y-2">
      <%!-- Editing protection --%>
      <div class="rounded-xl border border-line bg-base-100 px-3 py-2.5 shadow-sm">
        <label for="toggle_lock_graph" class="flex cursor-pointer items-center justify-between gap-3">
          <div class="min-w-0">
            <div class="flex items-center gap-1.5">
              <span class="text-xs font-semibold text-base-content">Editing</span>
              <.icon
                name="hero-lock-closed"
                class="h-3.5 w-3.5 text-muted-content"
                tooltip="When editing is on, signed-in people with access can add to this grid."
              />
            </div>
            <p class="mt-0.5 text-[11px] leading-4 text-muted-content">
              On allows signed-in people with access to contribute.
            </p>
          </div>

          <div class="flex items-center gap-2">
            <span class={[
              "daisy-badge daisy-badge-sm h-auto",
              "inline-flex rounded-full px-2 py-0.5 text-[10px] font-semibold",
              if(!@graph_struct.is_locked,
                do: "bg-success/12 text-success",
                else: "bg-base-300 text-muted-content"
              )
            ]}>
              {if !@graph_struct.is_locked, do: "Editable", else: "Read only"}
            </span>

            <input
              type="checkbox"
              id="toggle_lock_graph"
              class="daisy-toggle daisy-toggle-success shrink-0"
              checked={!@graph_struct.is_locked}
              name="toggle_lock_graph"
              phx-click="toggle_lock_graph"
            />
          </div>
        </label>
      </div>
    </div>
    """
  end
end
