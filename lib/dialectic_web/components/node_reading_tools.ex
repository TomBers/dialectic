defmodule DialecticWeb.NodeReadingTools do
  use DialecticWeb, :html

  alias DialecticWeb.Utils.NodeTitleHelper

  attr :id, :string, required: true
  attr :title, :string, required: true
  attr :prominent?, :boolean, default: false

  def question_prompt(assigns) do
    [question | remaining] = String.split(assigns.title, ~r/(?<=\?)\s+/u, parts: 2)
    context = List.first(remaining)

    assigns =
      assign(assigns,
        question: question,
        context: context,
        prominent_title?: assigns.prominent? && is_nil(context) && String.length(question) <= 100
      )

    ~H"""
    <div class="min-w-0 max-w-[65ch]">
      <h2
        id={@id}
        class={[
          "reader-heading wrap-anywhere text-base-content",
          if(@prominent_title?,
            do: "reader-title-origin font-semibold leading-snug text-balance",
            else: "reader-question-title font-medium leading-[1.45] text-pretty"
          )
        ]}
      >
        {@question}
      </h2>
      <p
        :if={@context && @context != ""}
        id={@id <> "-context"}
        data-reader-prompt-opening
        class="reader-prose mt-2 font-normal text-pretty text-base-content"
      >
        {@context}
      </p>
    </div>
    """
  end

  attr :node, :map, required: true
  attr :prefix, :string, required: true

  attr :graph_id, :string, default: nil

  def source_passage(assigns) do
    parent = List.first(Map.get(assigns.node, :parents) || [])
    source = Map.get(assigns.node, :source_text)

    parent =
      if assigns.node.class == "answer" && source && parent && parent.class == "question" do
        if assigns.graph_id do
          case Dialectic.Graph.GraphActions.find_node(assigns.graph_id, parent.id) do
            %{parents: [original | _]} -> original
            _ -> nil
          end
        end
      else
        parent
      end

    assigns = assign(assigns, source: source, parent: parent)

    ~H"""
    <div
      :if={is_binary(@source) && @source != "" && @parent && !@parent.deleted}
      id={"#{@prefix}-source-passage-#{@node.id}"}
      class="mb-3 border-s-2 border-primary/60 ps-3"
    >
      <p class="text-xs font-semibold text-muted-content">About this passage</p>
      <blockquote class="my-1 max-h-36 overflow-auto whitespace-pre-wrap break-words font-serif text-base">
        “{@source}”
      </blockquote>
      <button
        type="button"
        id={"#{@prefix}-return-to-source-#{@node.id}"}
        phx-click="navigate_to_node"
        phx-value-node_id={@parent.id}
        class="inline-flex min-h-9 items-center gap-1 text-xs font-semibold text-primary hover:underline"
      >
        <.icon name="hero-arrow-up-left" class="size-3.5" /> View original answer
      </button>
    </div>
    """
  end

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
        <span>{if(@bookmarked?, do: "Saved", else: "Save")}</span>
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
