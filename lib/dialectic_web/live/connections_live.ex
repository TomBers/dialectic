defmodule DialecticWeb.ConnectionsLive do
  use DialecticWeb, :live_view

  alias Dialectic.Integrations.OAuth

  on_mount {DialecticWeb.UserAuth, :ensure_authenticated}

  @impl true
  def mount(_params, _session, socket) do
    connections =
      Enum.map(OAuth.list_connections(socket.assigns.current_user), fn grant ->
        %{
          id: grant.id,
          connected_at: Calendar.strftime(grant.inserted_at, "%d %b %Y at %H:%M UTC"),
          scopes: String.split(grant.scope),
          name:
            case OAuth.client(grant.client_id) do
              %{name: name} -> name
              _ -> "Connected app"
            end
        }
      end)

    {:ok,
     assign(socket,
       page_title: "My connected apps",
       noindex: true,
       connections: connections,
       mcp_testing?: Application.get_env(:dialectic, :dev_routes, false),
       mcp_resource: OAuth.resource(),
       mcp_scopes: Enum.join(OAuth.scopes(), " ")
     ), layout: false}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <DialecticWeb.McpOAuthHTML.connections
        current_user={@current_user}
        connections={@connections}
        mcp_testing?={@mcp_testing?}
        mcp_resource={@mcp_resource}
        mcp_scopes={@mcp_scopes}
      />
    </Layouts.app>
    """
  end
end
