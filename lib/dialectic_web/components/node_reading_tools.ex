defmodule DialecticWeb.NodeReadingTools do
  use DialecticWeb, :html

  alias DialecticWeb.Utils.NodeTitleHelper

  attr :prefix, :string, required: true
  attr :node_id, :string, required: true
  attr :bookmarked?, :boolean, required: true
  attr :highlight_count, :integer, required: true
  attr :open?, :boolean, required: true
  attr :toggle_target, :any, default: nil
  attr :bookmark_description, :string, default: nil
  attr :shortcut, :boolean, default: false

  def node_actions(assigns) do
    assigns =
      assign(assigns,
        actions_id:
          if(assigns.prefix == "reader",
            do: "reader-reading-tools-#{assigns.node_id}",
            else: "graph-node-actions-#{assigns.node_id}"
          ),
        bookmark_title:
          assigns.bookmark_description ||
            if(assigns.bookmarked?, do: "Remove bookmark", else: "Save for later")
      )

    ~H"""
    <div
      id={@actions_id}
      role="group"
      aria-label="Reading tools"
      class="node-reading-actions"
    >
      <button
        id={"#{@prefix}-bookmark-node-#{@node_id}"}
        type="button"
        phx-click={if(@bookmarked?, do: "unnote", else: "note")}
        phx-value-node={@node_id}
        data-reader-shortcut={if(@shortcut, do: "b")}
        aria-keyshortcuts={if(@shortcut, do: "Alt+Shift+B")}
        aria-label="Save for later"
        aria-describedby={
          if(@bookmark_description, do: "#{@prefix}-bookmark-description-#{@node_id}")
        }
        aria-pressed={to_string(@bookmarked?)}
        title={@bookmark_title}
        class="daisy-btn daisy-btn-ghost h-auto node-menu-action node-save-action"
      >
        <span aria-hidden="true" class="inline-flex">
          <.icon
            name={if(@bookmarked?, do: "hero-bookmark-solid", else: "hero-bookmark")}
            class="h-3.5 w-3.5"
          />
        </span>
        <span>Save</span>
        <span :if={@bookmark_description} id={"#{@prefix}-bookmark-description-#{@node_id}"} hidden>
          {@bookmark_description}
        </span>
      </button>
      <button
        id={"#{@prefix}-node-#{@node_id}-highlights"}
        type="button"
        phx-click="toggle_node_highlights"
        phx-value-node-id={@node_id}
        phx-target={@toggle_target}
        aria-expanded={to_string(@open?)}
        aria-controls={"#{@prefix}-node-#{@node_id}-highlight-list"}
        aria-label={"Highlights (#{@highlight_count})"}
        class="daisy-btn daisy-btn-ghost h-auto node-menu-action node-highlights-action"
      >
        <span aria-hidden="true" class="inline-flex">
          <.icon name="hero-pencil" class="h-3.5 w-3.5" />
        </span>
        <span>Highlights</span>
        <span aria-hidden="true" class="tabular-nums opacity-80">{@highlight_count}</span>
      </button>
    </div>
    """
  end

  attr :prefix, :string, required: true
  attr :node_id, :string, required: true
  attr :graph_id, :string, required: true
  attr :highlights, :list, required: true
  attr :open?, :boolean, required: true

  def node_highlights(assigns) do
    ~H"""
    <ol :if={@open?} id={"#{@prefix}-node-#{@node_id}-highlight-list"} class="node-highlight-list">
      <li :if={@highlights == []} class="py-3 text-xs leading-5 text-base-content">
        Select text in this answer to save a highlighted passage.
      </li>
      <li
        :for={{highlight, index} <- Enum.with_index(@highlights, 1)}
        class="grid grid-cols-[1.5rem_minmax(0,1fr)] items-start gap-2 py-3"
      >
        <span class="pt-0.5 text-right text-xs font-semibold leading-5 text-warning">{index}.</span>
        <div class="min-w-0">
          <button
            id={"#{@prefix}-highlight-link-#{highlight.id}"}
            type="button"
            phx-click={
              JS.push("highlight_clicked",
                value: %{id: highlight.id, node_id: @node_id, source: "node_list"}
              )
            }
            class="daisy-btn daisy-btn-ghost h-auto whitespace-normal w-full rounded-md text-left text-sm italic leading-5 text-base-content hover:text-primary focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
            title="Jump to this highlighted passage"
          >{highlight_excerpt(highlight)}</button>
          <div
            :if={highlight.links && highlight.links != []}
            class="mt-2 flex flex-wrap items-center gap-1.5"
          >
            <span class="text-[10px] font-semibold uppercase tracking-[0.12em] text-primary">Connected ideas</span>
            <button
              :for={link <- highlight.links}
              id={"#{@prefix}-highlight-link-#{highlight.id}-node-#{link.node_id}"}
              type="button"
              phx-click="navigate_to_node"
              phx-value-node_id={link.node_id}
              class="daisy-btn daisy-btn-outline h-auto whitespace-normal inline-flex max-w-full items-start gap-1.5 rounded-md border border-line bg-base-100 px-2.5 py-1.5 text-left text-xs font-medium leading-4 text-primary hover:border-primary focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
              title="Open connected idea"
            >
              <.icon name="hero-link" class="mt-0.5 h-3 w-3 shrink-0" />
              <span class="min-w-0 whitespace-normal break-words">{highlight_link_title(
                @graph_id,
                link.node_id
              )}</span>
            </button>
          </div>
        </div>
      </li>
    </ol>
    """
  end

  defp highlight_excerpt(%{selected_text_snapshot: text}) when is_binary(text) do
    case String.trim(text) do
      "" -> "Highlighted passage"
      trimmed -> trimmed
    end
  end

  defp highlight_excerpt(_highlight), do: "Highlighted passage"

  defp highlight_link_title(graph_id, node_id) do
    case GraphManager.find_node_by_id(graph_id, node_id) do
      nil -> "Connected idea"
      node -> NodeTitleHelper.extract_node_title(node, max_length: 160)
    end
  end
end
