defmodule DialecticWeb.LearningComponents do
  use DialecticWeb, :html

  slot :inner_block, required: true

  def sidebar(assigns) do
    ~H"""
    <div id="learning-sidebar-shell" class="contents">
      <div id="learning-sidebar-controller" phx-hook="LearningSidebar" phx-update="ignore"></div>
      <div id="learning-sidebar-backdrop" aria-hidden="true"></div>
      <aside
        id="learning-sidebar"
        aria-label="Topics and collections"
        class="min-w-0 space-y-3 lg:sticky lg:top-14 lg:max-h-[calc(100dvh-4.25rem)] lg:overflow-y-auto lg:overscroll-contain lg:rounded-box lg:border lg:border-line lg:bg-base-100 lg:p-2"
      >
        <div class="flex items-center justify-between gap-3 lg:hidden">
          <h2 id="learning-browse-title" class="font-serif text-xl font-semibold">
            Browse My Learning
          </h2>
          <button
            id="learning-browse-close"
            type="button"
            aria-label="Close topics and collections"
            class="daisy-btn daisy-btn-ghost inline-flex h-11 w-11 shrink-0 items-center justify-center rounded-md text-muted-content hover:bg-base-100"
          >
            <.icon name="hero-x-mark" class="h-5 w-5" />
          </button>
        </div>
        {render_slot(@inner_block)}
      </aside>
    </div>
    """
  end

  attr :items, :any, required: true
  attr :selected, :any, required: true
  attr :saved_kind, :string, required: true
  slot :inner_block

  def folder_tree(assigns) do
    ~H"""
    <section id="learning-collections-group" aria-labelledby="learning-collections-heading">
      <h2
        id="learning-collections-heading"
        data-learning-folder-drop="root"
        class="mb-1 mt-3 rounded-field border-t border-line px-2 pt-3 text-sm font-semibold data-[drag-over=true]:ring-2 data-[drag-over=true]:ring-primary"
      >
        Collections
      </h2>
      <div id="learning-collections" phx-update="stream" class="space-y-1">
        <p
          id="learning-collections-empty"
          class="hidden px-2 py-1.5 text-xs leading-relaxed text-muted-content only:block"
        >
          Create a collection to group your grids.
        </p>
        <div
          :for={{id, folder} <- @items}
          id={id}
          class="flex items-center"
          style={"padding-left: #{folder.depth * 0.75}rem"}
        >
          <button
            :if={folder.has_children?}
            id={"learning-expand-#{folder.id}"}
            type="button"
            phx-click="toggle_folder"
            phx-value-id={folder.id}
            aria-expanded={to_string(folder.expanded?)}
            aria-label={"#{if(folder.expanded?, do: "Collapse", else: "Expand")} #{folder.name}"}
            class="daisy-btn daisy-btn-ghost inline-flex h-11 w-11 shrink-0 items-center justify-center rounded text-muted-content hover:bg-base-100 lg:h-auto lg:w-auto lg:p-1"
          >
            <.icon
              name={if(folder.expanded?, do: "hero-chevron-down", else: "hero-chevron-right")}
              class="h-4 w-4"
            />
          </button>
          <.link
            id={"collections-#{folder.id}"}
            patch={~p"/my/learning?#{%{collection: folder.id, saved: @saved_kind}}"}
            draggable="true"
            data-learning-folder-drag={folder.id}
            data-learning-drop={folder.id}
            data-learning-folder-drop={folder.id}
            aria-current={if(@selected && @selected.id == folder.id, do: "page")}
            title={folder.path}
            class={[
              "flex min-h-11 min-w-0 flex-1 items-center gap-2 rounded-field px-2 py-1.5 text-sm data-[drag-over=true]:ring-2 data-[drag-over=true]:ring-primary lg:min-h-9",
              if(@selected && @selected.id == folder.id,
                do: "bg-primary/12 font-semibold text-primary",
                else: "text-muted-content hover:bg-base-200 hover:text-base-content"
              )
            ]}
          >
            <.icon name="hero-folder" class="size-4 shrink-0" />
            <span class="min-w-0 flex-1 break-words">{folder.name}</span>
            <span
              aria-label={"#{folder.grid_count} #{if(folder.grid_count == 1, do: "grid", else: "grids")}"}
              class="text-xs tabular-nums"
            >{folder.grid_count}</span>
          </.link>
        </div>
      </div>
      {render_slot(@inner_block)}
    </section>
    """
  end
end
