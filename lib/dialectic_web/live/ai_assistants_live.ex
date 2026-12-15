defmodule DialecticWeb.AiAssistantsLive do
  use DialecticWeb, :live_view

  alias Dialectic.Integrations.OAuth

  on_mount {DialecticWeb.UserAuth, :mount_current_user}

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       page_title: "RationalGrid MCP — Explore ideas with your AI assistant",
       page_title_suffix: "",
       og_image: DialecticWeb.Endpoint.url() <> ~p"/images/rationalgrid-social.png",
       page_description:
         "Connect your AI assistant to RationalGrid. Explore questions, examine claims, save connected ideas, and share a finished grid with your permission.",
       mcp_resource: OAuth.resource()
     ), layout: false}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <DialecticWeb.McpOAuthHTML.feature current_user={@current_user} mcp_resource={@mcp_resource} />
    </Layouts.app>
    """
  end
end
