defmodule DialecticWeb.LearningPreview do
  use DialecticWeb, :html

  @topic "Borges and infinity"
  @answer_title "The Library of Babel"
  @excerpt "every possible book of a fixed length"

  attr :branch, :string, required: true, values: ~w(answer passage)

  def grid(assigns) do
    assigns = assign(assigns, excerpt: @excerpt)

    ~H"""
    <figure
      id="home-grid-preview"
      class="min-w-0 rounded-2xl border border-strong-line/60 bg-base-100 shadow-xl"
      aria-labelledby="home-example-title"
    >
      <figcaption class="flex flex-wrap items-center justify-between gap-2 border-b border-line px-4 py-3 text-sm sm:px-5">
        <span
          id="home-example-title"
          class="inline-flex items-center gap-2 font-semibold text-primary"
        >
          <.icon name="hero-squares-2x2" class="size-4" /> Interactive example
        </span>
        <span class="text-muted-content">Borges and infinity</span>
      </figcaption>
      <div class="rounded-b-2xl bg-[radial-gradient(circle,color-mix(in_oklab,var(--color-line)_52%,transparent)_1px,transparent_1px)] bg-[length:17px_17px] p-4 sm:p-5">
        <div class="rounded-xl border border-line bg-base-200 p-4">
          <p class="flex items-start gap-2 font-serif text-xl font-semibold leading-snug">
            <.icon name="hero-question-mark-circle" class="mt-1 size-5 shrink-0 text-primary" />
            Could a library contain every possible book?
          </p>
          <p id="home-grid-preview-answer" class="mt-2 text-[0.9375rem] leading-6">
            <span class="sr-only">Example AI answer</span>
            In <cite>The Library of Babel</cite>, Borges imagines a library containing <mark class={[
              "rounded-sm px-0.5 text-base-content",
              if(@branch == "passage",
                do: "bg-warning/25 underline decoration-warning/70 underline-offset-2",
                else: "bg-transparent"
              )
            ]}>{@excerpt}</mark>. It holds your life story, along with every possible mistake in it.
          </p>
        </div>
        <div aria-hidden="true" class="mx-auto h-3 w-px bg-strong-line"></div>
        <p
          id="home-branch-label"
          class="mx-auto w-fit rounded-full border border-line bg-base-100 px-3 py-1 text-xs font-semibold text-muted-content"
        >
          Choose a follow-up
        </p>
        <div aria-hidden="true" class="mx-auto h-2 w-px bg-strong-line max-sm:hidden"></div>
        <div
          aria-hidden="true"
          class="mx-auto h-3 w-1/2 border-x border-t border-strong-line max-sm:hidden"
        >
        </div>
        <div
          role="group"
          aria-labelledby="home-branch-label"
          class="grid gap-2 max-sm:mt-3 sm:grid-cols-2 sm:gap-3"
        >
          <button
            :for={
              {branch, icon, label, prompt} <- [
                {"answer", "hero-document-text", "Whole answer",
                 "How could I tell which story is true?"},
                {"passage", "hero-pencil-square", "Selected passage",
                 "Why does a fixed length matter?"}
              ]
            }
            id={"home-branch-#{branch}"}
            type="button"
            phx-click="choose_branch"
            phx-value-branch={branch}
            aria-pressed={to_string(@branch == branch)}
            aria-controls="home-example-reply"
            class="flex flex-col gap-1.5 rounded-xl border border-strong-line bg-base-100 p-3 text-start hover:border-primary focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary aria-pressed:border-primary aria-pressed:bg-base-200 aria-pressed:ring-1 aria-pressed:ring-primary"
          >
            <span class={[
              "flex w-full items-center gap-1.5 text-xs font-semibold",
              if(@branch == branch, do: "text-primary", else: "text-muted-content")
            ]}>
              <.icon name={icon} class="size-4 shrink-0" /> {label}
              <.icon
                :if={@branch == branch}
                name="hero-check-circle-solid"
                class="ms-auto size-4 shrink-0"
              />
            </span>
            <span class="text-pretty text-sm font-medium leading-5">{prompt}</span>
          </button>
        </div>
        <div
          aria-hidden="true"
          class={[
            "h-4 w-px bg-primary max-sm:mx-auto",
            if(@branch == "answer", do: "sm:ms-[25%]", else: "sm:ms-[75%]")
          ]}
        >
        </div>
        <div
          id="home-example-reply"
          role="status"
          aria-atomic="true"
          class="rounded-xl border border-primary/40 bg-base-200 px-4 py-3"
        >
          <p class="flex items-center gap-1.5 text-xs font-semibold text-primary">
            <.icon name="hero-sparkles" class="size-4" /> Example AI reply
          </p>
          <p class="mt-1 text-pretty text-sm leading-6">
            <%= if @branch == "passage" do %>
              With an alphabet of A and B, the only two-letter books are AA, AB, BA and BB. Allow any length and the list never ends.
            <% else %>
              You could check the story against a diary. But if the diary came from the same library, you’d still need outside evidence to trust it.
            <% end %>
          </p>
        </div>
      </div>
    </figure>
    """
  end

  def library(assigns) do
    assigns = assign(assigns, topic: @topic, answer_title: @answer_title, excerpt: @excerpt)

    ~H"""
    <figure
      id="home-library-preview"
      aria-label="Example of finding a saved passage in My Learning"
      class="rounded-xl border border-accent/35 bg-base-100"
    >
      <figcaption class="flex flex-wrap items-center gap-2 rounded-t-xl border-b border-accent/35 bg-accent/12 px-4 py-3 text-sm font-semibold sm:px-5">
        <.icon name="hero-squares-2x2" class="h-4 w-4 text-accent" /> My Learning
        <span class="ms-auto font-normal text-muted-content">Example</span>
      </figcaption>
      <div class="px-4 py-4 sm:px-5">
        <div
          id="home-preview-collection"
          class="flex flex-wrap items-center gap-2 text-sm text-primary"
        >
          <.icon name="hero-folder" class="h-4 w-4 shrink-0" />
          <span class="font-semibold">Literature and maths</span>
          <.icon name="hero-chevron-right" class="h-3 w-3 shrink-0" />
          <span>Borges</span>
        </div>
        <p
          id="home-preview-search"
          class="mt-3 flex items-center gap-2 rounded-md border border-line bg-base-200 px-3 py-2 text-sm text-base-content"
        >
          <.icon name="hero-magnifying-glass" class="h-4 w-4 shrink-0 text-muted-content" />
          <span><span class="sr-only">Example search:</span>fixed length</span>
        </p>
        <div class="mt-3 rounded-md border border-line p-3">
          <p class="font-serif text-lg font-semibold leading-6">{@topic}</p>
          <p
            id="home-preview-topic"
            class="mt-1 flex items-center gap-1.5 text-xs font-medium text-primary"
          >
            <.icon name="hero-tag" class="h-3.5 w-3.5 shrink-0" /> Infinity
          </p>
          <div
            id="home-preview-bookmark"
            class="mt-3 flex items-center gap-2 text-sm leading-5 text-primary"
          >
            <.icon name="hero-bookmark" class="h-4 w-4 shrink-0" />
            <span><span class="sr-only">Bookmark</span>{@answer_title}</span>
          </div>
          <blockquote
            id="home-preview-highlight"
            class="mt-2 border-l-2 border-warning/35 bg-warning/12 px-3 py-1.5 text-sm leading-5 text-base-content"
          >
            <span class="sr-only">Matching highlight:</span>
            {@excerpt}
          </blockquote>
          <p id="home-preview-note" class="mt-3 text-sm leading-6">
            <span class="flex items-center gap-1.5 font-semibold text-accent">
              <.icon name="hero-lock-closed" class="size-3.5" /> Your private note
            </span>
            A finite library could still be too big to search. How would anyone find a particular book?
          </p>
        </div>
      </div>
    </figure>
    """
  end
end
