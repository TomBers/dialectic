defmodule Dialectic.Graph.Vertex do
  require Logger

  @derive {Jason.Encoder,
           only: [
             :id,
             :content,
             :class,
             :user,
             :noted_by,
             :deleted,
             :source_text,
             :source_reference,
             :prompt_kind,
             :guided_plan,
             :guided_submissions,
             :response_level,
             :grounding_metadata
           ]}
  @valid_classes [
    "thesis",
    "antithesis",
    "synthesis",
    "answer",
    "learning_plan",
    "assumption",
    "premise",
    "conclusion",
    "user",
    "question",
    "origin",
    "ideas",
    "explain",
    # Cluster 1 — Core Inquiry Moves
    "clarify",
    "assumptions",
    "counterexample",
    "implications",
    "blind_spots",
    # Cluster 2 — Context & Dialectical Expansion
    "says_who",
    "who_disagrees",
    "steel_man",
    "what_if"
  ]
  # Define a custom type for class validation
  # @type class :: "assumption" | "premise" | "conclusion"
  defstruct id: nil,
            content: "",
            class: "",
            user: "",
            parent: nil,
            parents: [],
            children: [],
            noted_by: [],
            deleted: false,
            compound: false,
            source_text: nil,
            source_reference: nil,
            prompt_kind: nil,
            guided_plan: nil,
            guided_submissions: [],
            guided_submission: nil,
            response_level: nil,
            grounding_metadata: nil

  # Add a function to validate the class
  def validate_class(class) when class in @valid_classes, do: {:ok, class}
  def validate_class(_), do: {:error, "Invalid class. Must be one of: #{inspect(@valid_classes)}"}

  # IMPORTANT - defines fields that should be serialised
  def serialize(vertex) do
    # Handle backward compatibility: prefer source_text, fall back to source_highlight_id
    source_text_value = Map.get(vertex, :source_text) || Map.get(vertex, :source_highlight_id)

    %{
      id: vertex.id,
      content: vertex.content,
      class: vertex.class,
      user: vertex.user,
      parent: vertex.parent,
      noted_by: vertex.noted_by,
      deleted: vertex.deleted,
      compound: vertex.compound,
      source_text: source_text_value,
      source_reference: Map.get(vertex, :source_reference),
      prompt_kind: vertex.prompt_kind,
      guided_plan: Map.get(vertex, :guided_plan),
      guided_submissions: Map.get(vertex, :guided_submissions, []),
      response_level: Map.get(vertex, :response_level),
      grounding_metadata: Map.get(vertex, :grounding_metadata)
    }
  end

  defp flag_set?(value), do: value in [true, "true"]

  def visible?(%{deleted: deleted, compound: compound}),
    do: not flag_set?(deleted) and not flag_set?(compound)

  def visible?(_), do: false

  def deserialize(%__MODULE__{} = data) do
    %{data | deleted: flag_set?(data.deleted), compound: flag_set?(data.compound)}
  end

  def deserialize(data) do
    # Handle backward compatibility: prefer source_text, fall back to source_highlight_id
    source_text_value = data["source_text"] || data["source_highlight_id"]

    %Dialectic.Graph.Vertex{
      id: data["id"],
      content: data["content"],
      class: data["class"],
      user: data["user"],
      parent: data["parent"],
      noted_by: data["noted_by"],
      deleted: flag_set?(data["deleted"]),
      compound: flag_set?(data["compound"]),
      source_text: source_text_value,
      source_reference: data["source_reference"],
      prompt_kind: data["prompt_kind"],
      guided_plan: data["guided_plan"],
      guided_submissions: data["guided_submissions"] || [],
      response_level: data["response_level"],
      grounding_metadata: data["grounding_metadata"]
    }
  end

  def add_noted_by(vertex, user) do
    %{vertex | noted_by: [user | vertex.noted_by]}
  end

  def remove_noted_by(vertex, user) do
    %{vertex | noted_by: vertex.noted_by -- [user]}
  end

  def delete_vertex(vertex) do
    %{vertex | deleted: true}
  end

  # ----------------------------

  def changeset(vertex, params \\ %{}) do
    types = %{
      id: :string,
      content: :string,
      class: :string,
      user: :string,
      noted_by: {:array, :string}
    }

    {vertex, types}
    |> Ecto.Changeset.cast(params, Map.keys(types))
  end

  def add_relatives(node, graph) do
    parents = find_parents(graph, node)
    children = find_children(graph, node)
    %{node | parents: parents, children: children}
  end

  def build_context(node, graph, limit) do
    allowed_parent = Map.get(node, :parent)

    collect_parents(graph, node.id, allowed_parent)
    |> Enum.map(&add_node_context(&1, graph))
    |> enforce_limit(limit)
    |> Enum.join("\n\n")
  end

  defp enforce_limit([], _limit), do: []

  defp enforce_limit([_ | t] = list, limit) do
    cnt = Enum.reduce(list, 0, fn x, acc -> acc + estimate_tokens(x) end)

    if cnt <= limit do
      list
    else
      enforce_limit(t, limit)
    end
  end

  defp estimate_tokens(text) do
    # For example, assume 1 token per 4 characters.
    String.length(text) |> Kernel./(4) |> Float.ceil() |> trunc()
  end

  def add_node_context(node_id, graph) do
    case :digraph.vertex(graph, node_id) do
      {_id, dat} -> dat.content
      _ -> ""
    end
  end

  def collect_parents(graph, vertex, allowed_parent) do
    graph
    |> :digraph.in_neighbours(vertex)
    |> Enum.sort_by(&vertex_sort_key/1)
    |> Enum.reduce({[], MapSet.new()}, fn parent_id, {result, visited} ->
      collect_parent(graph, parent_id, allowed_parent, result, visited)
    end)
    |> elem(0)
  end

  def collect_parents(graph, vertex), do: collect_parents(graph, vertex, nil)

  defp collect_parent(graph, node_id, allowed_parent, result, visited) do
    if MapSet.member?(visited, node_id) do
      {result, visited}
    else
      visited = MapSet.put(visited, node_id)

      case :digraph.vertex(graph, node_id) do
        {^node_id, label} ->
          parent_group = Map.get(label, :parent)
          compound? = Map.get(label, :compound, false)
          question? = Map.get(label, :class) == "question"
          within_group? = is_nil(allowed_parent) or parent_group == allowed_parent

          if not compound? and within_group? do
            {result, visited} =
              graph
              |> :digraph.in_neighbours(node_id)
              |> Enum.sort_by(&vertex_sort_key/1)
              |> Enum.reduce({result, visited}, fn parent_id, {result, visited} ->
                collect_parent(graph, parent_id, allowed_parent, result, visited)
              end)

            if question?, do: {result, visited}, else: {result ++ [node_id], visited}
          else
            {result, visited}
          end

        _ ->
          {result, visited}
      end
    end
  end

  defp vertex_sort_key(id) when is_integer(id), do: {0, id, Integer.to_string(id)}

  defp vertex_sort_key(id) when is_binary(id) do
    case Integer.parse(id) do
      {number, ""} -> {0, number, id}
      _non_numeric -> {1, 0, id}
    end
  end

  defp vertex_sort_key(id), do: {2, 0, inspect(id)}

  def find_leaf_nodes(graph) do
    :digraph.vertices(graph)
    |> Enum.filter(fn vertex ->
      :digraph.out_degree(graph, vertex) == 0
    end)
    |> Enum.map(fn node_id ->
      {_, dat} = :digraph.vertex(graph, node_id)
      add_relatives(dat, graph)
    end)
    |> Enum.reject(fn node ->
      node.compound == true
    end)
  end

  @doc """
  Adds a *group* vertex whose ID **is the title string itself**
  and tags every child vertex with `parent: title`.

  Returns the same `:digraph.graph()` handle (mutated in place).
  """
  @spec add_group(:digraph.graph(), String.t(), [String.t()]) :: :digraph.graph()
  def add_group(graph, title, child_ids) do
    # 1.  create the new compound‑node vertex
    :digraph.add_vertex(
      graph,
      # vertex ID == title
      title,
      # Cytoscape‑friendly payload
      %Dialectic.Graph.Vertex{id: title, compound: true}
    )

    # 2.  update each child so Cytoscape knows its parent
    Enum.each(child_ids, fn id ->
      case :digraph.vertex(graph, id) do
        false ->
          # skip unknown IDs (or raise)
          :ok

        {^id, old_label} ->
          new_label = Map.put(old_label, :parent, title)
          # replace label in place
          :digraph.add_vertex(graph, id, new_label)
      end
    end)

    # ← same reference, now mutated
    graph
  end

  def change_parent(graph, node_id, parent_id) do
    case :digraph.vertex(graph, node_id) do
      false ->
        # Skip unknown IDs (or raise)
        :ok

      {^node_id, old_label} ->
        # Get the old parent ID before changing
        old_parent_id = Map.get(old_label, :parent)

        # Assign the new parent
        new_label = Map.put(old_label, :parent, parent_id)
        :digraph.add_vertex(graph, node_id, new_label)

        # Only if we are removing node from group
        if parent_id == nil do
          check_and_remove_if_empty(graph, old_parent_id)
        end

        graph
    end
  end

  # Simpler helper function to check if a compound node is empty and remove if needed
  def check_and_remove_if_empty(graph, parent_id) do
    case :digraph.vertex(graph, parent_id) do
      false ->
        :ok

      {^parent_id, parent_label} ->
        # Only proceed if this is a compound node
        if Map.get(parent_label, :compound, false) do
          # Check if any node has this parent
          has_children =
            Enum.any?(:digraph.vertices(graph), fn vertex_id ->
              vertex_id != parent_id and
                case :digraph.vertex(graph, vertex_id) do
                  {^vertex_id, label} -> Map.get(label, :parent) == parent_id
                  _ -> false
                end
            end)

          # If no children found and it's a compound node, remove it
          if not has_children do
            :digraph.del_vertex(graph, parent_id)
          end
        end
    end
  end

  def find_parents(graph, vertex) do
    parents =
      :digraph.in_edges(graph, vertex.id)
      |> Enum.flat_map(fn edge_id ->
        case :digraph.edge(graph, edge_id) do
          {_edge, parent_id, _child_id, _label} ->
            case :digraph.vertex(graph, parent_id) do
              {_id, v} -> [v]
              _ -> []
            end

          _ ->
            []
        end
      end)

    if parents == [] and :digraph.in_degree(graph, vertex.id) > 0 do
      Logger.warning("Vertex #{vertex.id} has in-degree > 0 but find_parents returned empty list")
    end

    parents
  end

  def find_children(graph, vertex) do
    children =
      :digraph.out_edges(graph, vertex.id)
      |> Enum.flat_map(fn edge_id ->
        case :digraph.edge(graph, edge_id) do
          {_edge, _parent_id, child_id, _label} ->
            case :digraph.vertex(graph, child_id) do
              {_id, v} -> [v]
              _ -> []
            end

          _ ->
            []
        end
      end)

    if children == [] and :digraph.out_degree(graph, vertex.id) > 0 do
      Logger.warning(
        "Vertex #{vertex.id} has out-degree > 0 but find_children returned empty list"
      )
    end

    children
  end

  def to_cytoscape_format(graph) do
    # IO.inspect(graph, label: "Cytoscape graph")
    # Get all vertices and edges from the digraph
    vertices = :digraph.vertices(graph)
    edges = :digraph.edges(graph)

    # Convert vertices to cytoscape nodes format
    nodes =
      Enum.flat_map(vertices, fn vertex ->
        # Get the vertex label/data from the digraph
        case :digraph.vertex(graph, vertex) do
          {_vid, %{compound: true}} ->
            []

          {vid, %{deleted: false} = dat} ->
            # Create cytoscape node format
            [
              %{
                classes: dat.class,
                data: %{id: vid, content: dat.content}
              }
            ]

          _ ->
            []
        end
      end)

    visible_ids = MapSet.new(nodes, & &1.data.id)

    # Only include edges between rendered ideas; stored group data is unchanged.
    edges =
      Enum.flat_map(edges, fn edge ->
        with {_, v1, v2, _} <- :digraph.edge(graph, edge),
             true <- MapSet.member?(visible_ids, v1) and MapSet.member?(visible_ids, v2),
             {source_id, %{deleted: false}} <- :digraph.vertex(graph, v1),
             {target_id, %{deleted: false} = target_data} <- :digraph.vertex(graph, v2) do
          # Create edge ID from source and target names
          edge_id = source_id <> "_" <> target_id

          # Create cytoscape edge format
          [
            %{
              data: %{
                id: edge_id,
                source: source_id,
                target: target_id,
                relation:
                  Map.get(target_data, :prompt_kind) || Map.get(target_data, :class, "related")
              }
            }
          ]
        else
          _ -> []
        end
      end)

    # Combine nodes and edges into final format
    nodes ++ edges
  end
end
