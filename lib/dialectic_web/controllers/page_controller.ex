defmodule DialecticWeb.PageController do
  use DialecticWeb, :controller

  def community_search(conn, params) do
    query = Dialectic.Search.normalize_query(params["q"] || params["search"] || "")
    browse_params = Map.take(params, ["page", "tag", "size", "sort"])
    browse_params = Map.merge(browse_params, %{"category" => "all", "search" => query})
    redirect(conn, to: ~p"/community?#{browse_params}")
  end

  def my_graphs(conn, _params) do
    redirect(conn, to: ~p"/my/learning")
  end

  def view_all(conn, params) do
    redirect(conn, to: ~p"/?#{params}")
  end

  def generate_tags(conn, %{"title" => title}) do
    case Dialectic.DbActions.Graphs.get_graph_by_title(title) do
      nil ->
        conn
        |> put_flash(:error, "Graph not found.")
        |> redirect(to: ~p"/")

      graph ->
        generate_graph_tags(conn, graph)
    end
  end

  defp generate_graph_tags(%{assigns: %{current_user: nil}} = conn, _graph) do
    conn
    |> put_flash(:error, "Sign in or create an account to contribute to this grid.")
    |> redirect(to: ~p"/users/log_in")
  end

  defp generate_graph_tags(conn, graph) do
    if Dialectic.DbActions.Sharing.can_edit?(conn.assigns[:current_user], graph) do
      Dialectic.Categorisation.AutoTagger.tag_graph(graph)

      referer = get_req_header(conn, "referer") |> List.first()

      conn =
        conn
        |> put_flash(:info, "Generating tags for \"#{graph.title}\" in the background...")

      if referer do
        redirect(conn, external: referer)
      else
        redirect(conn, to: ~p"/")
      end
    else
      conn
      |> put_status(:forbidden)
      |> text("You do not have permission to edit this grid")
    end
  end

  # def graph_json(conn, %{"graph_name" => graph_id_uri}) do
  #   graph_name = URI.decode(graph_id_uri)
  #   graph = Graphs.get_graph_by_title(graph_name).data
  #   json(conn, graph)
  # end

  def graph_md(conn, %{"graph_name" => graph_id_uri} = params) do
    graph_name = URI.decode(graph_id_uri)
    graph_struct = Dialectic.DbActions.Graphs.get_graph_by_slug_or_title(graph_name)
    current_user = conn.assigns[:current_user]

    cond do
      is_nil(graph_struct) ->
        conn
        |> put_status(:not_found)
        |> text("Grid not found")

      # Check access control: public, owner, shared, or valid token
      not has_access?(current_user, graph_struct, params) ->
        conn
        |> put_status(:forbidden)
        |> text("You do not have permission to access this graph")

      true ->
        graph = Dialectic.Graph.Serialise.json_to_graph(graph_struct.data)

        # Convert the graph to markdown
        markdown_content =
          Dialectic.Linear.ThreadedConv.prepare_conversation(graph)
          |> Enum.map(&(&1.content <> "\n\n"))

        # Use slug for filename if available, otherwise title
        # Sanitize filename to remove any CR/LF or unsafe characters
        base_filename =
          if graph_struct.slug, do: graph_struct.slug, else: graph_struct.title

        safe_filename =
          base_filename
          |> String.replace(~r/[^A-Za-z0-9_.-]/, "_")
          |> String.slice(0, 200)

        safe_filename = "#{safe_filename}.md"

        conn
        |> put_resp_content_type("text/markdown")
        |> put_resp_header("content-disposition", "attachment; filename=#{safe_filename}")
        |> send_resp(200, markdown_content)
    end
  end

  def graph_json_extract(conn, %{"graph_name" => graph_id_uri} = params) do
    conn = put_resp_header(conn, "cache-control", "no-store")
    graph_name = URI.decode(graph_id_uri)
    graph_struct = Dialectic.DbActions.Graphs.get_graph_by_slug_or_title(graph_name)
    current_user = conn.assigns[:current_user]

    cond do
      is_nil(graph_struct) ->
        conn
        |> put_status(:not_found)
        |> json(%{error: "Grid not found"})

      # Check access control: public, owner, shared, or valid token
      not has_access?(current_user, graph_struct, params) ->
        conn
        |> put_status(:forbidden)
        |> json(%{error: "You do not have permission to access this graph"})

      true ->
        # Extract graph using the Extractor module
        {:ok, extracted_data} =
          Dialectic.Graph.Extractor.extract_for_image_generation(graph_struct)

        # Use slug for filename if available, otherwise title
        # Sanitize filename to remove any CR/LF or unsafe characters
        base_filename =
          if graph_struct.slug, do: graph_struct.slug, else: graph_struct.title

        safe_filename =
          base_filename
          |> String.replace(~r/[^A-Za-z0-9_.-]/, "_")
          |> String.slice(0, 200)

        safe_filename = "#{safe_filename}.json"

        conn
        |> put_resp_content_type("application/json")
        |> put_resp_header("content-disposition", "attachment; filename=#{safe_filename}")
        |> json(extracted_data)
    end
  end

  # Check if user has access to the graph (same logic as LiveViews)
  defp has_access?(user, graph_struct, params) do
    Dialectic.DbActions.Sharing.can_access?(user, graph_struct, Map.get(params, "token"))
  end

  def thinking_tools(conn, _params) do
    render(conn, :thinking_tools,
      page_title: "Thinking tools — Build your understanding with RationalGrid",
      page_title_suffix: "",
      page_description:
        "Choose tools to understand an idea, test a claim, expand your thinking, compare perspectives and connect what you learn. Practical examples for each tool.",
      og_image: DialecticWeb.Endpoint.url() <> ~p"/images/rationalgrid-social.png",
      tool_groups: DialecticWeb.ThinkingTools.groups()
    )
  end

  def guide(conn, _params) do
    render(conn, :how,
      page_title: "Guide to RationalGrid",
      page_description:
        "Get to know your AI workshop. Use tools to question, explain, and challenge ideas, then organise and share your work with RationalGrid."
    )
  end

  def ai_exploration(conn, _params) do
    render(conn, :ai_exploration,
      page_title: "FAQs and AI for Topic Exploration",
      page_description:
        "Find answers about RationalGrid's thinking tools, sources, My Learning, grid privacy and exports, and learn how to use AI to explore a topic."
    )
  end
end
