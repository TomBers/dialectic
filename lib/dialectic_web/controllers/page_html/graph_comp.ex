defmodule DialecticWeb.PageHtml.GraphComp do
  use DialecticWeb, :live_component

  def render(assigns) do
    assigns = assign(assigns, :variant, assigns[:variant] || :glass)
    assigns = assign(assigns, :compact, assigns[:compact] || false)

    ~H"""
    <div class={[
      "daisy-card group h-full rounded-lg ring-1 transition-colors",
      container_class(@variant)
    ]}>
      <.link navigate={@link} class="absolute inset-0 z-0 rounded-lg">
        <span class="sr-only">View {@title}</span>
      </.link>

      <div class={[
        "daisy-card-body h-full gap-0 pointer-events-none relative z-10",
        @compact && "px-2.5 py-2.5",
        !@compact && "px-3 py-3"
      ]}>
        <h3 class={[
          "font-semibold text-sm leading-snug line-clamp-2",
          title_class(@variant)
        ]}>
          {@title}
        </h3>

        <%= if author_visible?(author_name = assigns[:author_name]) do %>
          <%= if is_binary(assigns[:author_link]) and assigns[:author_link] != "" do %>
            <.link
              navigate={@author_link}
              class={[
                "daisy-badge daisy-badge-sm h-auto relative z-20 pointer-events-auto transition-colors hover:opacity-90",
                @compact &&
                  "mt-1.5 inline-flex w-fit items-center gap-1 rounded-full px-2 py-0.5 text-xs font-semibold ring-1 ring-inset",
                !@compact &&
                  "mt-2 inline-flex w-fit items-center gap-1 rounded-full px-2.5 py-1 text-xs font-semibold ring-1 ring-inset",
                author_class(@variant)
              ]}
            >
              <.icon name="hero-user-circle" class="w-3.5 h-3.5" />
              {author_text(author_name, assigns[:author_label])}
            </.link>
          <% else %>
            <p class={[
              "daisy-badge daisy-badge-sm h-auto",
              @compact &&
                "mt-1.5 inline-flex w-fit items-center gap-1 rounded-full px-2 py-0.5 text-xs font-semibold ring-1 ring-inset",
              !@compact &&
                "mt-2 inline-flex w-fit items-center gap-1 rounded-full px-2.5 py-1 text-xs font-semibold ring-1 ring-inset",
              author_class(@variant)
            ]}>
              <.icon name="hero-user-circle" class="w-3.5 h-3.5" />
              {author_text(author_name, assigns[:author_label])}
            </p>
          <% end %>
        <% end %>

        <div class={[
          @compact && "mt-1.5 flex flex-wrap gap-1",
          !@compact && "mt-2 flex flex-wrap gap-1.5"
        ]}>
          <%= if assigns[:node_count] do %>
            <%= if @node_count < 5 do %>
              <span class={[
                "daisy-badge daisy-badge-sm h-auto rounded-md px-2 py-0.5 text-[10px] font-bold ring-1 ring-inset",
                badge_class(@variant, :seedling)
              ]}>
                <.icon name="hero-sparkles" class="w-3 h-3 mr-1" /> Seedling
              </span>
            <% end %>

            <%= if @node_count > 20 do %>
              <span class={[
                "daisy-badge daisy-badge-sm h-auto rounded-md px-2 py-0.5 text-[10px] font-bold ring-1 ring-inset",
                badge_class(@variant, :deep_dive)
              ]}>
                <.icon name="hero-book-open" class="w-3 h-3 mr-1" /> Deep Dive
              </span>
            <% end %>
          <% end %>

          <%= if assigns[:tags] do %>
            <%= for tag <- @tags do %>
              <span class={[
                "daisy-badge daisy-badge-sm h-auto rounded-md px-2 py-0.5 text-[10px] font-bold ring-1 ring-inset transition-all hover:scale-105",
                tag_color_class(tag, @variant)
              ]}>
                {tag_label(tag)}
              </span>
            <% end %>
          <% end %>
        </div>

        <%= if is_nil(assigns[:tags]) or @tags == [] do %>
          <div class={[
            @compact && "mt-auto pt-1.5 flex justify-end pointer-events-auto",
            !@compact && "mt-auto pt-2 flex justify-end pointer-events-auto",
            footer_border_class(@variant)
          ]}>
            <%= if assigns[:generating] do %>
              <span class={[
                "daisy-badge daisy-badge-sm h-auto",
                "inline-flex items-center rounded-full px-2 py-0.5 text-[10px] font-bold ring-1 ring-inset animate-pulse",
                generating_class(@variant)
              ]}>
                Generating...
              </span>
            <% else %>
              <%= if assigns[:is_live] do %>
                <button
                  type="button"
                  phx-click="generate_tags"
                  phx-value-title={@title}
                  class={[
                    "daisy-btn daisy-btn-ghost h-auto",
                    "inline-flex items-center rounded-full px-2 py-0.5 text-[10px] font-bold ring-1 ring-inset transition-all shadow-sm",
                    generate_button_class(@variant)
                  ]}
                >
                  ✨ Generate Tags
                </button>
              <% else %>
                <.form for={%{}} action={~p"/graphs/#{@title}/generate_tags"} method="post">
                  <button
                    type="submit"
                    class={[
                      "daisy-btn daisy-btn-ghost h-auto",
                      "inline-flex items-center rounded-full px-2 py-0.5 text-[10px] font-bold ring-1 ring-inset transition-all shadow-sm",
                      generate_button_class(@variant)
                    ]}
                  >
                    ✨ Generate Tags
                  </button>
                </.form>
              <% end %>
            <% end %>
          </div>
        <% end %>
      </div>
    </div>
    """
  end

  defp tag_color_class(tag, variant) do
    colors =
      case variant do
        :light ->
          [
            "bg-error/12 text-error ring-error/20",
            "bg-secondary/12 text-secondary ring-secondary/20",
            "bg-warning/12 text-warning ring-warning/20",
            "bg-primary/12 text-primary ring-primary/20",
            "bg-primary/12 text-primary ring-primary/20",
            "bg-success/12 text-success ring-success/20",
            "bg-primary/12 text-primary ring-primary/20",
            "bg-info/12 text-info ring-info/20",
            "bg-info/12 text-info ring-info/20",
            "bg-info/12 text-info ring-info/20",
            "bg-accent/12 text-accent ring-accent/20",
            "bg-accent/12 text-accent ring-accent/20",
            "bg-accent/12 text-accent ring-accent/20",
            "bg-accent/12 text-accent ring-accent/20",
            "bg-accent/12 text-accent ring-accent/20"
          ]

        _ ->
          [
            "bg-error/15 text-error ring-error/30",
            "bg-secondary/15 text-secondary ring-secondary/30",
            "bg-warning/15 text-warning ring-warning/30",
            "bg-primary/15 text-primary ring-primary/30",
            "bg-primary/15 text-primary ring-primary/30",
            "bg-success/15 text-success ring-success/30",
            "bg-primary/15 text-primary ring-primary/30",
            "bg-info/15 text-info ring-info/30",
            "bg-info/15 text-info ring-info/30",
            "bg-info/15 text-info ring-info/30",
            "bg-accent/15 text-accent ring-accent/30",
            "bg-accent/15 text-accent ring-accent/30",
            "bg-accent/15 text-accent ring-accent/30",
            "bg-accent/15 text-accent ring-accent/30",
            "bg-accent/15 text-accent ring-accent/30"
          ]
      end

    idx = :erlang.phash2(tag, length(colors))
    Enum.at(colors, idx)
  end

  defp container_class(:light) do
    "bg-base-100 text-base-content ring-line hover:bg-base-200 hover:ring-line shadow-sm hover:shadow-md"
  end

  defp container_class(:home) do
    "bg-gradient-to-br from-neutral/85 via-accent/21 to-neutral/85 text-base-content ring-line/20 hover:ring-info/40 hover:from-neutral/95 hover:via-accent/24 hover:to-neutral/95 shadow-[0_8px_24px_color-mix(in_oklab,_var(--color-info)_14%,_transparent)] hover:shadow-[0_14px_34px_color-mix(in_oklab,_var(--color-info)_19%,_transparent)]"
  end

  defp container_class(_glass) do
    "bg-base-100/10 text-base-content ring-line/15 hover:bg-base-100/15 hover:ring-line/25 shadow-md"
  end

  defp title_class(:light), do: "text-base-content"
  defp title_class(:home), do: "text-base-content group-hover:text-info transition-colors"
  defp title_class(_glass), do: "text-base-content"

  defp author_class(:light), do: "bg-base-300 text-base-content ring-line"
  defp author_class(:home), do: "bg-info/5 text-info ring-info/40"
  defp author_class(_glass), do: "bg-base-100/15 text-base-content ring-line/20"

  defp badge_class(:light, :seedling) do
    "bg-gradient-to-r from-success/12 to-primary/12 text-success ring-success/20"
  end

  defp badge_class(:light, :deep_dive) do
    "bg-gradient-to-r from-info/12 to-accent/12 text-info ring-info/10"
  end

  defp badge_class(:home, :seedling) do
    "bg-success/4 text-success ring-success/40"
  end

  defp badge_class(:home, :deep_dive) do
    "bg-info/4 text-info ring-info/40"
  end

  defp badge_class(_glass, :seedling) do
    "bg-success/15 text-success ring-success/30"
  end

  defp badge_class(_glass, :deep_dive) do
    "bg-info/15 text-info ring-info/30"
  end

  defp footer_border_class(:light), do: "border-t border-line"
  defp footer_border_class(:home), do: "border-t border-line/15"
  defp footer_border_class(_glass), do: "border-t border-line/10"

  defp generating_class(:light) do
    "bg-base-300 text-muted-content ring-strong-line/10"
  end

  defp generating_class(:home) do
    "bg-neutral/25 text-base-content/80 ring-line/20"
  end

  defp generating_class(_glass) do
    "bg-base-100/10 text-base-content/80 ring-line/15"
  end

  defp generate_button_class(:light) do
    "bg-gradient-to-r from-accent/12 to-accent/12 text-accent ring-accent/10 hover:from-accent/19 hover:to-accent/19"
  end

  defp generate_button_class(:home) do
    "bg-info/5 text-info ring-info/40 hover:bg-info/8"
  end

  defp generate_button_class(_glass) do
    "bg-base-100/10 text-base-content ring-line/15 hover:bg-base-100/15"
  end

  defp author_text(author_name, author_label) do
    prefix = if is_binary(author_label) and author_label != "", do: author_label <> " ", else: ""
    prefix <> author_name
  end

  defp author_visible?(author_name) when is_binary(author_name) do
    normalized = author_name |> String.trim() |> String.downcase()
    normalized != "" and normalized not in ["anonymous", "anon", "-"]
  end

  defp author_visible?(_), do: false
end
