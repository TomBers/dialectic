defmodule DialecticWeb.ColUtils do
  @moduledoc """
  Centralizes the color schemes and Tailwind classes for different node types.
  Uses static strings to ensure Tailwind CSS generation.
  """

  alias Dialectic.Responses.GuidedLearningPlan

  # Backward compatibility alias
  def message_border_class(type), do: border_class(type)

  @doc """
  Returns the border class for the node card.
  """
  def border_class("origin"), do: "border-line"
  def border_class("question"), do: "border-info"
  def border_class("user"), do: "border-primary"
  def border_class("answer"), do: "border-strong-line"
  def border_class("learning_plan"), do: "border-accent"
  def border_class("thesis"), do: "border-success"
  def border_class("antithesis"), do: "border-error"
  def border_class("synthesis"), do: "border-accent"
  def border_class("ideas"), do: "border-secondary"
  # Cluster 1 — Core Inquiry Moves
  def border_class("clarify"), do: "border-primary"
  def border_class("assumptions"), do: "border-warning"
  def border_class("counterexample"), do: "border-error"
  def border_class("implications"), do: "border-accent"
  def border_class("blind_spots"), do: "border-accent"
  # Cluster 2 — Context & Dialectical Expansion
  def border_class("says_who"), do: "border-info"
  def border_class("who_disagrees"), do: "border-error"
  def border_class("steel_man"), do: "border-warning"
  def border_class("what_if"), do: "border-accent"
  # Cluster 3 — Clarity & Communication
  def border_class(_), do: "border-line"

  @doc """
  Returns the class string for the badge (pill) in the node header.
  Includes background, text color, and ring.
  """
  def badge_class("origin"), do: "bg-neutral text-base-content ring-1 ring-line/10"
  def badge_class("question"), do: "bg-info/12 text-info ring-1 ring-info/10"
  def badge_class("user"), do: "bg-primary/12 text-primary ring-1 ring-primary/10"
  def badge_class("answer"), do: "bg-base-300 text-base-content ring-1 ring-strong-line/10"

  def badge_class("learning_plan"),
    do: "bg-accent/12 text-accent ring-1 ring-accent/10"

  def badge_class("thesis"), do: "bg-success/12 text-success ring-1 ring-success/10"
  def badge_class("antithesis"), do: "bg-error/12 text-error ring-1 ring-error/10"
  def badge_class("synthesis"), do: "bg-accent/12 text-accent ring-1 ring-accent/10"
  def badge_class("ideas"), do: "bg-secondary/12 text-secondary ring-1 ring-secondary/10"
  # Cluster 1 — Core Inquiry Moves
  def badge_class("clarify"), do: "bg-primary/12 text-primary ring-1 ring-primary/10"
  def badge_class("assumptions"), do: "bg-warning/12 text-warning ring-1 ring-warning/10"
  def badge_class("counterexample"), do: "bg-error/12 text-error ring-1 ring-error/10"
  def badge_class("implications"), do: "bg-accent/12 text-accent ring-1 ring-accent/10"
  def badge_class("blind_spots"), do: "bg-accent/12 text-accent ring-1 ring-accent/10"
  # Cluster 2 — Context & Dialectical Expansion
  def badge_class("says_who"), do: "bg-info/12 text-info ring-1 ring-info/10"
  def badge_class("who_disagrees"), do: "bg-error/12 text-error ring-1 ring-error/10"
  def badge_class("steel_man"), do: "bg-warning/12 text-warning ring-1 ring-warning/10"
  def badge_class("what_if"), do: "bg-accent/12 text-accent ring-1 ring-accent/10"
  # Cluster 3 — Clarity & Communication
  def badge_class(_), do: "bg-base-300 text-muted-content ring-1 ring-strong-line/10"

  def tool_color_class("highlight"),
    do: "bg-warning/8 text-warning ring-1 ring-warning/70"

  def tool_color_class("pros_cons"),
    do: "tool-pro-con-icon text-base-content ring-1 ring-line"

  def tool_color_class(type), do: badge_class(type)

  @doc """
  Returns the class string for the small colored dot in the minimap/tree view.
  """
  def dot_class("origin"), do: "bg-neutral"
  def dot_class("question"), do: "bg-info"
  def dot_class("user"), do: "bg-primary"
  def dot_class("answer"), do: "bg-strong-line"
  def dot_class("learning_plan"), do: "bg-accent"
  def dot_class("thesis"), do: "bg-success"
  def dot_class("antithesis"), do: "bg-error"
  def dot_class("synthesis"), do: "bg-accent"
  def dot_class("ideas"), do: "bg-secondary"
  # Cluster 1 — Core Inquiry Moves
  def dot_class("clarify"), do: "bg-primary"
  def dot_class("assumptions"), do: "bg-warning"
  def dot_class("counterexample"), do: "bg-error"
  def dot_class("implications"), do: "bg-accent"
  def dot_class("blind_spots"), do: "bg-accent"
  # Cluster 2 — Context & Dialectical Expansion
  def dot_class("says_who"), do: "bg-info"
  def dot_class("who_disagrees"), do: "bg-error"
  def dot_class("steel_man"), do: "bg-warning"
  def dot_class("what_if"), do: "bg-accent"
  # Cluster 3 — Clarity & Communication
  def dot_class(_), do: "bg-strong-line"

  @doc """
  Returns the accent classes for advanced-tool cards in node and selection toolbars.
  """
  def advanced_tool_surface_class("clarify"),
    do:
      "border-2 border-primary/80 bg-gradient-to-br from-base-100 to-primary/8 hover:border-primary/35"

  def advanced_tool_surface_class("assumptions"),
    do:
      "border-2 border-warning/80 bg-gradient-to-br from-base-100 to-warning/8 hover:border-warning/35"

  def advanced_tool_surface_class("counterexample"),
    do:
      "border-2 border-error/80 bg-gradient-to-br from-base-100 to-error/8 hover:border-error/35"

  def advanced_tool_surface_class("implications"),
    do:
      "border-2 border-accent/80 bg-gradient-to-br from-base-100 to-accent/8 hover:border-accent/35"

  def advanced_tool_surface_class("blind_spots"),
    do:
      "border-2 border-accent/80 bg-gradient-to-br from-base-100 to-accent/8 hover:border-accent/35"

  def advanced_tool_surface_class("says_who"),
    do: "border-2 border-info/80 bg-gradient-to-br from-base-100 to-info/8 hover:border-info/35"

  def advanced_tool_surface_class("who_disagrees"),
    do:
      "border-2 border-error/80 bg-gradient-to-br from-base-100 to-error/8 hover:border-error/35"

  def advanced_tool_surface_class("steel_man"),
    do:
      "border-2 border-warning/80 bg-gradient-to-br from-base-100 to-warning/8 hover:border-warning/35"

  def advanced_tool_surface_class("what_if"),
    do:
      "border-2 border-accent/80 bg-gradient-to-br from-base-100 to-accent/8 hover:border-accent/35"

  def advanced_tool_surface_class(_),
    do: "border-2 border-line/80 bg-gradient-to-br from-base-100 to-base-200/70 hover:border-line"

  @doc "Returns the shared icon for a critical-thinking tool."
  def advanced_tool_icon(type) do
    case GuidedLearningPlan.fetch(type) do
      {:ok, tool} -> tool.icon
      :error -> "hero-wrench-screwdriver"
    end
  end

  @doc "Returns the short shared explanation for a critical-thinking tool."
  def advanced_tool_description(type) do
    case GuidedLearningPlan.fetch(type) do
      {:ok, tool} -> tool.description
      :error -> "Use this tool to take the idea further."
    end
  end

  @doc """
  Returns the icon chip classes for advanced-tool buttons.
  """
  def advanced_tool_icon_class("clarify"), do: "bg-primary/12 text-primary"
  def advanced_tool_icon_class("assumptions"), do: "bg-warning/12 text-warning"
  def advanced_tool_icon_class("counterexample"), do: "bg-error/12 text-error"
  def advanced_tool_icon_class("implications"), do: "bg-accent/12 text-accent"
  def advanced_tool_icon_class("blind_spots"), do: "bg-accent/12 text-accent"
  def advanced_tool_icon_class("says_who"), do: "bg-info/12 text-info"
  def advanced_tool_icon_class("who_disagrees"), do: "bg-error/12 text-error"
  def advanced_tool_icon_class("steel_man"), do: "bg-warning/12 text-warning"
  def advanced_tool_icon_class("what_if"), do: "bg-accent/12 text-accent"
  def advanced_tool_icon_class(_), do: "bg-base-300 text-base-content"

  @doc """
  Returns the accent text color for advanced-tool icons.
  """
  def advanced_tool_text_class("clarify"), do: "text-primary"
  def advanced_tool_text_class("assumptions"), do: "text-warning"
  def advanced_tool_text_class("counterexample"), do: "text-error"
  def advanced_tool_text_class("implications"), do: "text-accent"
  def advanced_tool_text_class("blind_spots"), do: "text-accent"
  def advanced_tool_text_class("says_who"), do: "text-info"
  def advanced_tool_text_class("who_disagrees"), do: "text-error"
  def advanced_tool_text_class("steel_man"), do: "text-warning"
  def advanced_tool_text_class("what_if"), do: "text-accent"
  def advanced_tool_text_class(_), do: "text-base-content"

  @doc """
  Returns shared selection-toolbar classes for advanced-tool buttons.
  """
  def advanced_tool_button_class(type), do: advanced_tool_surface_class(type)

  @doc """
  Returns a human-readable label for a node type.
  """
  def node_type_label("origin"), do: "Origin"
  def node_type_label("question"), do: "Question"
  def node_type_label("user"), do: "User Comment"
  def node_type_label("answer"), do: "Answer"
  def node_type_label("learning_plan"), do: "Learning Plan"
  def node_type_label("thesis"), do: "Pro / Supporting Point"
  def node_type_label("antithesis"), do: "Con / Counterpoint"
  def node_type_label("synthesis"), do: "Synthesis / Balanced View"
  def node_type_label("ideas"), do: "Related Ideas"
  # Cluster 1 — Core Inquiry Moves
  def node_type_label("clarify"), do: "Clarify Terms"
  def node_type_label("assumptions"), do: "Assumptions"
  def node_type_label("counterexample"), do: "Counterexample"
  def node_type_label("implications"), do: "Implications"
  def node_type_label("blind_spots"), do: "Blind Spots"
  # Cluster 2 — Context & Dialectical Expansion
  def node_type_label("says_who"), do: "Source Check"
  def node_type_label("who_disagrees"), do: "Who Disagrees?"
  def node_type_label("steel_man"), do: "Steel Man"
  def node_type_label("what_if"), do: "What If?"
  # Cluster 3 — Clarity & Communication
  def node_type_label(_), do: "Node"

  @doc """
  Returns a description explaining the node type and its color.
  """
  def node_type_description("origin"), do: "The starting point of the conversation (Black)"
  def node_type_description("question"), do: "A question posed to the AI (Blue)"
  def node_type_description("user"), do: "A comment or thought from a user (Dark Green)"
  def node_type_description("answer"), do: "An AI-generated response (Gray)"

  def node_type_description("learning_plan"),
    do: "An interactive plan of recommended actions and paths (Indigo)"

  def node_type_description("thesis"), do: "A supporting argument or pro point (Green)"
  def node_type_description("antithesis"), do: "A counterargument or con point (Red)"

  def node_type_description("synthesis"),
    do: "A balanced synthesis of multiple perspectives (Purple)"

  def node_type_description("ideas"), do: "Related ideas and connections (Orange)"
  # Cluster 1 — Core Inquiry Moves
  def node_type_description("clarify"),
    do: "Clarify terms and conceptual boundaries — 'What do you mean by…?' (Teal)"

  def node_type_description("assumptions"),
    do: "Hidden assumptions — 'What has to be true?' (Amber)"

  def node_type_description("counterexample"), do: "Testing limits — 'Is that always true?' (Red)"
  def node_type_description("implications"), do: "Tracing consequences — 'So what?' (Indigo)"

  def node_type_description("blind_spots"),
    do: "Missing perspectives — 'What's missing?' (Purple)"

  # Cluster 2 — Context & Dialectical Expansion
  def node_type_description("says_who"), do: "Source and evidence check — 'Says who?' (Sky)"
  def node_type_description("who_disagrees"), do: "Mapping dissent — 'Who disagrees?' (Rose)"

  def node_type_description("steel_man"), do: "Strongest version of the argument (Yellow)"

  def node_type_description("what_if"),
    do: "Counterfactual exploration — 'What if we change X?' (Fuchsia)"

  # Cluster 3 — Clarity & Communication
  def node_type_description(_), do: "A node in the conversation"
end
