defmodule DialecticWeb.GuideLive do
  use DialecticWeb, :live_view

  on_mount {DialecticWeb.UserAuth, :mount_current_user}

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, page(socket.assigns.live_action)), layout: false}
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <%= case @live_action do %>
        <% :guide -> %>
          <DialecticWeb.PageHTML.how current_user={@current_user} />
        <% :thinking_tools -> %>
          <DialecticWeb.PageHTML.thinking_tools
            current_user={@current_user}
            tool_groups={@tool_groups}
          />
        <% :ai_exploration -> %>
          <DialecticWeb.PageHTML.ai_exploration current_user={@current_user} />
      <% end %>
    </Layouts.app>
    """
  end

  defp page(:thinking_tools) do
    [
      page_title: "Thinking tools — Build your understanding with RationalGrid",
      page_title_suffix: "",
      page_description:
        "Choose tools to understand an idea, test a claim, expand your thinking, compare perspectives and connect what you learn. Practical examples for each tool.",
      og_image: DialecticWeb.Endpoint.url() <> ~p"/images/rationalgrid-social.png",
      tool_groups: DialecticWeb.ThinkingTools.groups()
    ]
  end

  defp page(:guide) do
    [
      page_title: "Guide to RationalGrid",
      page_description:
        "Get to know your AI workshop. Use tools to question, explain, and challenge ideas, then organise and share your work with RationalGrid."
    ]
  end

  defp page(:ai_exploration) do
    [
      page_title: "FAQs and AI for Topic Exploration",
      page_description:
        "Find answers about RationalGrid's thinking tools, sources, My Learning, grid privacy and exports, and learn how to use AI to explore a topic."
    ]
  end
end
