defmodule DialecticWeb.SourceStatus do
  @moduledoc false
  use DialecticWeb, :html

  attr :node, :map, required: true
  attr :id, :string, required: true

  def source_status(assigns) do
    count = length(Dialectic.LLM.Grounding.sources(Map.get(assigns.node, :grounding_metadata)))

    visible? =
      count > 0 and
        Map.get(assigns.node, :class) not in ["origin", "question", "user", "learning_plan"] and
        String.trim(Map.get(assigns.node, :content) || "") != ""

    assigns = assign(assigns, count: count, visible?: visible?)

    ~H"""
    <p
      :if={@visible?}
      id={@id}
      data-source-status="links_returned"
      class="mt-3 text-xs leading-5 text-muted-content"
    >
      <strong>{@count} source {if @count == 1, do: "link", else: "links"} returned.</strong>
      Claims have not been independently verified.
    </p>
    """
  end

  attr :node, :map, required: true
  attr :id, :string, required: true

  def action_targets(assigns) do
    targets =
      assigns.node
      |> Map.get(:guided_plan)
      |> Dialectic.Responses.GuidedLearningPlan.actions()
      |> Enum.map(&Map.get(&1, :target))
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq_by(& &1.node_id)

    assigns = assign(assigns, :targets, targets)

    ~H"""
    <div :if={@targets != []} id={@id} class="mt-3 text-sm text-muted-content">
      <p :for={target <- @targets}>Actions apply to: <strong>{target.title}</strong></p>
    </div>
    """
  end
end
