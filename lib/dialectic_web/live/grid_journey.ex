defmodule DialecticWeb.GridJourney do
  use DialecticWeb, :html
  alias DialecticWeb.Utils.NodeTitleHelper
  alias Dialectic.Linear.ThreadedConv

  @card_icons %{
    "origin" => "hero-flag",
    "question" => "hero-question-mark-circle",
    "answer" => "hero-sparkles",
    "user" => "hero-chat-bubble-left",
    "thesis" => "hero-hand-thumb-up",
    "antithesis" => "hero-hand-thumb-down",
    "synthesis" => "hero-arrows-pointing-in",
    "ideas" => "hero-light-bulb",
    "learning_plan" => "hero-academic-cap",
    "explain" => "hero-book-open",
    "clarify" => "hero-magnifying-glass",
    "counterexample" => "hero-x-circle",
    "what_if" => "hero-arrows-right-left"
  }
  @thinking_icons ~w(assumptions implications blind_spots says_who who_disagrees steel_man)

  defp card_icon(type) when type in @thinking_icons,
    do: DialecticWeb.ColUtils.advanced_tool_icon(type)

  defp card_icon(type), do: Map.get(@card_icons, type, "hero-document-text")

  def card_icons(assigns) do
    assigns = assign(assigns, :types, Map.keys(@card_icons) ++ @thinking_icons)

    ~H"""
    <div id="grid-card-icons" hidden aria-hidden="true">
      <span
        :for={type <- @types}
        data-card-type={type}
        data-card-label={kind_label(%{class: type})}
      >
        <.icon name={card_icon(type)} />
      </span>
    </div>
    """
  end

  def visible?(%{deleted: deleted, compound: compound}), do: !deleted && !compound
  def visible?(_), do: false

  def children(node), do: ordered(node.children || [])

  defp ordered(nodes) do
    nodes
    |> Enum.filter(&visible?/1)
    |> Enum.sort_by(fn n ->
      case Integer.parse(n.id) do
        {number, ""} -> number
        _ -> n.id
      end
    end)
  end

  def branch_ids(graph_id, root) when is_binary(root) and root != "" do
    {_, graph} = GraphManager.get_graph(graph_id)

    if :digraph.vertex(graph, root) != false do
      ids = MapSet.new(:digraph_utils.reachable([root], graph))

      graph
      |> ThreadedConv.prepare_conversation()
      |> Enum.filter(&(visible?(&1) && MapSet.member?(ids, &1.id)))
      |> Enum.map(& &1.id)
      |> then(fn rows -> if root in rows, do: [root | List.delete(rows, root)], else: [] end)
    else
      []
    end
  end

  def branch_ids(_, _), do: []

  def outline(graph_id, user, highlights, recent) do
    {_, graph} = GraphManager.get_graph(graph_id)
    saved = MapSet.new(Dialectic.DbActions.Notes.list_noted_node_ids(graph_id, user))
    marked = MapSet.new(highlights, & &1.node_id)
    rows = graph |> ThreadedConv.prepare_conversation() |> Enum.filter(&visible?/1)

    {rows, _} =
      Enum.map_reduce(rows, [], fn row, stack ->
        ancestors = Enum.drop_while(stack, &(&1.indent >= row.indent))
        parent = List.first(ancestors)

        paired =
          row.class in ["answer", "learning_plan"] && parent &&
            parent.class in ["origin", "question"]

        item = %{
          id: row.id,
          label: kind_label(row),
          icon: card_icon(row.class),
          title: title(row),
          paired: paired,
          ancestors: Enum.map(ancestors, & &1.id),
          indent: Enum.count(ancestors, &(&1.class not in ["origin", "question"])),
          saved: MapSet.member?(saved, row.id),
          marked: MapSet.member?(marked, row.id),
          recent: Enum.find_index(recent, &(&1 == row.id))
        }

        {item, [row | ancestors]}
      end)

    parents = MapSet.new(rows, &List.first(&1.ancestors))
    Enum.map(rows, &Map.put(&1, :expandable, MapSet.member?(parents, &1.id)))
  end

  def kind_label(%{id: "1"}), do: "Starting question"
  def kind_label(%{class: "origin"}), do: "Starting question"
  def kind_label(%{class: "explain"}), do: "Explanation"
  def kind_label(%{class: "answer"}), do: "AI answer"
  def kind_label(%{class: "user"}), do: "Thought"
  def kind_label(%{class: "thesis"}), do: "Support"
  def kind_label(%{class: "antithesis"}), do: "Challenge"
  def kind_label(%{class: "synthesis"}), do: "Synthesis"
  def kind_label(node), do: DialecticWeb.ColUtils.node_type_label(node.class)

  def title(node) do
    if String.trim(node.content || "") == "",
      do: "Response in progress",
      else: NodeTitleHelper.extract_node_title(node, max_length: 150)
  end

  def entry(graph_id, node) do
    {_, graph} = GraphManager.get_graph(graph_id)

    count =
      graph
      |> :digraph.vertices()
      |> Enum.count(fn id ->
        case :digraph.vertex(graph, id) do
          {_, vertex} -> visible?(vertex)
          _ -> false
        end
      end)

    direct = children(node)
    first = List.first(direct)

    directions =
      case direct do
        [%{class: "answer", id: id}] -> children(GraphManager.find_node_by_id(graph_id, id))
        _ -> direct
      end

    %{count: count, first: first, directions: directions}
  end

  attr :node, :map, required: true

  def parents(assigns) do
    assigns = assign(assigns, :previous, ordered(assigns.node.parents || []))

    ~H"""
    <nav :if={@previous != []} aria-label="Previous ideas" class="mb-2">
      <button
        :for={parent <- @previous}
        type="button"
        id={"grid-parent-#{parent.id}"}
        phx-click="navigate_to_node"
        phx-value-node_id={parent.id}
        class="flex min-h-10 max-w-full items-center gap-1.5 rounded-md text-left text-xs font-medium text-muted-content hover:text-primary focus-visible:outline-primary"
        title={title(parent)}
      >
        <.icon name="hero-arrow-up-left" class="size-4 shrink-0" />
        <span class="truncate">{if parent.class in ["origin", "question"],
          do: "View question",
          else: "From " <> kind_label(parent)} · {title(parent)}</span>
      </button>
    </nav>
    """
  end

  attr :items, :list, required: true
  attr :entry, :any, default: nil
  attr :question, :boolean, default: false

  def directions(assigns) do
    ~H"""
    <nav
      :if={@entry || @items != []}
      aria-label="Explore from here"
      class="mt-4 border-t border-line pt-3"
      data-external="true"
    >
      <div class="mb-1 flex flex-wrap items-center justify-between gap-1">
        <h3 class="text-sm font-semibold">
          {if @entry, do: "Explore this conversation", else: "Explore from here"}
        </h3>
        <button
          :if={@entry}
          type="button"
          id="grid-origin-outline"
          phx-click="open_grid_overview"
          class="min-h-9 text-xs font-medium text-primary hover:underline"
        >{@entry.count} contributions</button>
      </div>
      <p :if={@entry && @items != []} class="mb-1 text-xs text-muted-content">
        {length(@items)} {if length(@items) == 1, do: "direction", else: "directions"} from {if @entry.first &&
                                                                                                  @entry.first.class ==
                                                                                                    "answer" &&
                                                                                                  @entry.first not in @items,
                                                                                                do:
                                                                                                  "the first answer",
                                                                                                else:
                                                                                                  "the starting question"}
      </p>
      <button
        :for={child <- @items}
        id={"grid-child-#{child.id}"}
        type="button"
        phx-click="navigate_to_node"
        phx-value-node_id={child.id}
        class="flex min-h-12 w-full items-center gap-2 rounded-lg px-2 py-2 text-left hover:bg-base-200 focus-visible:outline-primary"
      >
        <span class="min-w-0 flex-1">
          <span class="flex items-center gap-1.5 text-xs font-medium text-primary">
            <.icon name={card_icon(child.class)} class="size-4 shrink-0" />
            {if @question && child.class == "answer", do: "Read answer", else: kind_label(child)}
          </span>
          <span class="line-clamp-2 text-sm leading-5 wrap-anywhere">{title(child)}</span>
        </span>
        <.icon name="hero-arrow-right" class="size-4 shrink-0 text-muted-content" />
      </button>
    </nav>
    """
  end

  attr :node, :map, required: true
  attr :can_edit, :boolean, required: true

  def actions(assigns) do
    assigns = assign(assigns, :responses, children(assigns.node))

    ~H"""
    <div
      id="grid-action-menu"
      popover="auto"
      aria-label="Selected idea actions"
      phx-hook="GridActions"
      class="fixed inset-auto m-0 max-h-[75dvh] w-64 max-w-[95vw] overflow-y-auto rounded-xl border border-line bg-base-100 p-1.5 text-sm text-base-content shadow-xl"
    >
      <p class="line-clamp-2 px-2 py-1.5 text-xs font-semibold text-muted-content">{title(@node)}</p>
      <button
        :if={@node.class in ["origin", "question"] && @responses != []}
        id="grid-action-read"
        type="button"
        phx-click="navigate_to_node"
        phx-value-node_id={hd(@responses).id}
      >
        <.icon name="hero-book-open" class="size-4" />{if hd(@responses).class == "answer",
          do: "Read answer",
          else: "Open first response"}
      </button>
      <button
        :if={@can_edit && @node.class == "question" && @responses == [] && @node.id != "1"}
        type="button"
        id="grid-action-follow-up"
        data-grid-compose="ask"
        data-grid-reply={"grid-question-follow-up-#{@node.id}"}
      >
        <.icon name="hero-chat-bubble-left-right" class="size-4" />Ask a follow-up
      </button>
      <div
        :if={
          @can_edit && @node.class != "question" &&
            !DialecticWeb.GraphHelpers.origin_branching_disabled?(@node)
        }
        class="mb-1 border-b border-line pb-1"
      >
        <button
          :for={
            {action, text, icon} <- [
              {"ask", "Ask a question", "hero-chat-bubble-left-right"},
              {"thought", "Add a thought", "hero-pencil"},
              {"tools", "Thinking tools", "hero-light-bulb"},
              {"guide", "Guide my thinking", "hero-academic-cap"}
            ]
          }
          :if={action != "thought" || !DialecticWeb.GraphHelpers.origin_node?(@node)}
          id={"grid-action-#{action}"}
          type="button"
          data-grid-compose={action}
        >
          <.icon name={icon} class="size-4" />{text}
        </button>
        <button
          id="grid-action-combine"
          type="button"
          phx-value-id={@node.id}
          phx-click={
            JS.dispatch("toggle-panel", to: "#graph-layout", detail: %{id: "combine-drawer"})
            |> JS.push("node_combine")
          }
        >
          <.icon name="hero-arrows-pointing-in" class="size-4" />Combine ideas
        </button>
      </div>
      <button
        :if={@node.id != "1"}
        type="button"
        id="grid-focus-path"
        phx-click="set_reader_path"
        phx-value-id={@node.id}
      >
        <.icon name="hero-arrow-trending-up" class="size-4" />Show path to here
      </button>
      <button
        :if={@responses != [] && @node.id != "1"}
        id="grid-focus-branch"
        type="button"
        phx-click="explore_branch"
        phx-value-id={@node.id}
      >
        <.icon name="hero-share" class="size-4" />Explore this branch
      </button>
      <button id="grid-action-share" type="button" phx-click="open_share_modal"><.icon
        name="hero-link"
        class="size-4"
      />Share this idea</button>
    </div>
    """
  end
end
