defmodule DialecticWeb.OriginOnboardingComp do
  @moduledoc """
  A LiveComponent that renders onboarding instructions for using a grid page.

  ## Required Assigns
  - `:id` - Component ID (required by LiveComponent)
  """
  use DialecticWeb, :live_component

  @impl true
  def render(assigns) do
    ~H"""
    <div id={@id} class="space-y-5">
      <div class="space-y-1.5">
        <h4 class="reader-heading text-[15px] font-semibold leading-6 text-base-content">
          This grid starts with your question.
        </h4>
        <p class="text-[15px] leading-6 text-muted-content">
          Each box is a question, an AI answer, or a comment. Open one, then follow the
          branch that interests you. Share the grid to think together live.
        </p>
      </div>

      <section class="divide-y divide-line">
        <.guide_item
          icon="hero-arrow-uturn-right"
          icon_classes="bg-info/12 text-info ring-info"
          title="Open the first response"
          text="Click the connected box in the map to read the first answer."
        />

        <.guide_item
          icon="hero-question-mark-circle"
          icon_classes="bg-success/12 text-success ring-success"
          title="Ask from any idea"
          text="Use a suggested follow-up, select a phrase, or type your own question."
        />

        <.guide_item
          icon="hero-scale"
          icon_classes="bg-accent/12 text-accent ring-accent"
          title="Compare and connect"
          text="Try Test both sides, Find related ideas, or Connect another idea when you want the map to branch."
        />

        <.guide_item
          icon="hero-user-group"
          icon_classes="bg-warning/12 text-warning ring-warning"
          title="Think together live"
          text="Share the grid for real-time, multiplayer thinking around the same topic."
        />
      </section>

      <div class="flex flex-wrap items-center gap-3 border-t border-line pt-3">
        <.link
          href={~p"/intro/how"}
          class="inline-flex items-center gap-1.5 text-sm font-semibold text-primary underline decoration-primary underline-offset-4 transition hover:text-primary hover:decoration-primary"
        >
          <.icon name="hero-book-open" class="h-4 w-4" />
          <span>Open the full guide</span>
        </.link>

        <p class="text-xs leading-5 text-muted-content">
          A good first session is simple: read one node, ask one better question.
        </p>
      </div>
    </div>
    """
  end

  attr :icon, :string, required: true
  attr :marker, :string, default: "icon"
  attr :icon_classes, :string, required: true
  attr :title, :string, required: true
  attr :text, :string, required: true

  defp guide_item(assigns) do
    ~H"""
    <div class="py-2.5 first:pt-0 last:pb-0">
      <div class="flex items-center gap-3">
        <%= if @marker == "node" do %>
          <div
            class="inline-flex h-8 w-10 shrink-0 items-center justify-center rounded-xl border border-line bg-base-200 shadow-[0_2px_0_color-mix(in_oklab,_var(--color-info)_4%,_transparent),0_8px_18px_color-mix(in_oklab,_var(--color-info)_3%,_transparent)] ring-1 ring-line"
            aria-hidden="true"
          >
            <span class="flex w-5 flex-col gap-1">
              <span class="h-1 rounded-full bg-neutral/75"></span>
              <span class="h-1 rounded-full bg-strong-line/80"></span>
            </span>
          </div>
        <% else %>
          <div class={[
            "inline-flex h-8 w-8 shrink-0 items-center justify-center rounded-full ring-1",
            @icon_classes
          ]}>
            <.icon name={@icon} class="h-4 w-4" />
          </div>
        <% end %>

        <div class="min-w-0">
          <h4 class="reader-heading text-[15px] font-semibold leading-6 text-base-content">
            {@title}
          </h4>
          <p class="text-sm leading-6 text-muted-content">{@text}</p>
        </div>
      </div>
    </div>
    """
  end
end
