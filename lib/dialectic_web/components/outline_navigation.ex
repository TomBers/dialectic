defmodule DialecticWeb.OutlineNavigation do
  use DialecticWeb, :html

  attr :id, :string, required: true
  attr :rows, :list, required: true
  attr :selected_id, :string, default: nil
  attr :expanded_ids, :any, required: true
  attr :comment_ids, :any, required: true
  attr :path_ids, :any, required: true
  attr :graph, :map, required: true
  attr :params, :list, default: []
  attr :can_focus, :boolean, default: false
  attr :focused, :boolean, default: false
  attr :mobile, :boolean, default: false

  def outline_navigation(assigns) do
    rows = annotate_rows(assigns.rows)
    assigns = assign(assigns, :navigation_rows, rows)

    ~H"""
    <nav id={@id} aria-label="Conversation outline" class="space-y-1 p-3">
      <div
        :for={row <- @navigation_rows}
        id={"#{@id}-row-#{row.id}"}
        hidden={hidden_row?(row, @expanded_ids, @comment_ids)}
        data-turn={row.turn_id}
        class={[
          row.paired_question? && "rounded-t-lg border-s-2 border-line bg-base-200/50",
          row.paired_answer? && "mt-0! rounded-b-lg border-s-2 border-line bg-base-200/50"
        ]}
        style={"margin-left: #{min(row.turn_indent, 5) * 0.5}rem;"}
      >
        <div class="flex items-start gap-1">
          <.link
            id={"#{@id}-node-#{row.id}"}
            patch={graph_path(@graph, row.id, @params)}
            phx-click={if(@mobile, do: JS.dispatch("close-mobile-outline", to: "#outline-layout"))}
            aria-current={if(@selected_id == row.id, do: "location")}
            data-outline-selected={to_string(@selected_id == row.id)}
            title={row.full_title}
            class={[
              "flex min-h-11 min-w-0 flex-1 items-start gap-2 rounded-lg border px-2.5 py-2.5 text-sm leading-5 transition",
              if(@selected_id == row.id,
                do: "border-primary bg-primary font-semibold text-primary-content",
                else:
                  "border-transparent text-base-content hover:border-line hover:bg-base-100 hover:text-base-content"
              ),
              row.class == "user" && "text-xs"
            ]}
          >
            <.icon
              name={
                cond do
                  row.class in ["question", "origin"] || row.id == "1" -> "hero-question-mark-circle"
                  row.class == "user" -> "hero-chat-bubble-left"
                  true -> "hero-document-text"
                end
              }
              class={[
                "mt-0.5 h-4 w-4 shrink-0",
                if(@selected_id == row.id, do: "text-primary-content", else: "text-muted-content")
              ]}
            />
            <span class="min-w-0 flex-1">
              <span class="block text-[11px] leading-4 opacity-80">
                {cond do
                  row.id == "1" -> "Starting question"
                  row.class == "question" -> "Question"
                  row.class == "answer" -> "AI response"
                  true -> DialecticWeb.ColUtils.node_type_label(row.class)
                end}
              </span>
              <span class="line-clamp-2">{row.full_title}</span>
              <span
                :if={row.branch?}
                class={[
                  "mt-0.5 block text-[11px] font-normal",
                  if(@selected_id == row.id, do: "text-primary-content", else: "text-muted-content")
                ]}
              >{row.directions} paths</span>
            </span>
          </.link>
          <button
            :if={row.has_children?}
            id={"#{@id}-branch-#{row.id}"}
            type="button"
            phx-click="toggle_outline_branch"
            phx-value-id={row.id}
            aria-expanded={to_string(MapSet.member?(@expanded_ids, row.id))}
            aria-label={"#{if(MapSet.member?(@expanded_ids, row.id), do: "Collapse", else: "Expand")} #{row.title}"}
            class="daisy-btn daisy-btn-ghost inline-flex h-11 w-8 shrink-0 items-center justify-center rounded-lg text-muted-content hover:bg-base-300 hover:text-base-content"
          >
            <.icon
              name={
                if(MapSet.member?(@expanded_ids, row.id),
                  do: "hero-chevron-down",
                  else: "hero-chevron-right"
                )
              }
              class="h-3.5 w-3.5"
            />
          </button>
        </div>
        <button
          :if={row.comments > 0}
          id={"#{@id}-comments-#{row.id}"}
          type="button"
          phx-click="toggle_outline_comments"
          phx-value-id={row.id}
          aria-expanded={to_string(MapSet.member?(@comment_ids, row.id))}
          class="daisy-btn daisy-btn-ghost h-auto ml-8 inline-flex min-h-8 items-center gap-1.5 text-xs text-muted-content hover:text-primary"
        >
          <.icon name="hero-chat-bubble-left" class="h-3.5 w-3.5" /> {row.comments} {if(
            row.comments == 1,
            do: "comment",
            else: "comments"
          )}
        </button>
        <button
          :if={@selected_id == row.id && @can_focus && !@focused}
          id={if(@mobile, do: "outline-mobile-choose-path", else: "outline-choose-path")}
          type="button"
          phx-click="choose_path"
          class="daisy-btn daisy-btn-link h-auto mb-2 ml-3 inline-flex min-h-9 items-center gap-1.5 px-2 text-xs font-medium text-primary hover:underline"
        >
          <.icon name="hero-arrow-right-circle" class="h-3.5 w-3.5" /> Show path to here
        </button>
      </div>
    </nav>
    """
  end

  defp annotate_rows(rows) do
    {rows, _stack} =
      Enum.map_reduce(rows, [], fn row, stack ->
        ancestors = Enum.take_while(stack, fn {_id, indent} -> indent < row.indent end)

        parent_id =
          case List.last(ancestors) do
            {id, _} -> id
            _ -> nil
          end

        {Map.merge(row, %{ancestors: Enum.map(ancestors, &elem(&1, 0)), parent_id: parent_id}),
         ancestors ++ [{row.id, row.indent}]}
      end)

    children = Enum.group_by(rows, & &1.parent_id)
    rows_by_id = Map.new(rows, &{&1.id, &1})

    paired_questions =
      for row <- rows,
          row.class in ["question", "origin"],
          match?([%{class: "answer"}], Map.get(children, row.id)),
          into: MapSet.new(),
          do: row.id

    Enum.map(rows, fn row ->
      paired_answer? = MapSet.member?(paired_questions, row.parent_id)
      turn_indent = Enum.count(row.ancestors, &(!MapSet.member?(paired_questions, &1)))
      direct = Map.get(children, row.id, [])
      comments = Enum.count(direct, &(&1.class == "user"))
      directions = length(direct) - comments

      comment_parent_ids =
        [row.id | row.ancestors]
        |> Enum.map(&Map.fetch!(rows_by_id, &1))
        |> Enum.filter(&(&1.class == "user" && !is_nil(&1.parent_id)))
        |> Enum.map(& &1.parent_id)

      Map.merge(row, %{
        paired_question?: MapSet.member?(paired_questions, row.id),
        paired_answer?: paired_answer?,
        turn_indent: turn_indent,
        turn_id: if(paired_answer?, do: row.parent_id, else: row.id),
        has_children?: direct != [],
        comments: comments,
        directions: directions,
        branch?: directions > 1,
        comment_parent_ids: comment_parent_ids
      })
    end)
  end

  defp hidden_row?(row, expanded_ids, comment_ids) do
    Enum.any?(row.ancestors, &(not MapSet.member?(expanded_ids, &1))) ||
      Enum.any?(row.comment_parent_ids, &(not MapSet.member?(comment_ids, &1)))
  end
end
