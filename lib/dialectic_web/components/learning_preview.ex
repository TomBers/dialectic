defmodule DialecticWeb.LearningPreview do
  use DialecticWeb, :html

  @topic "Borges and infinity"
  @answer_title "The Library of Babel"
  @excerpt "every possible book of a fixed length"

  def grid(assigns) do
    assigns = assign(assigns, topic: @topic, excerpt: @excerpt)

    ~H"""
    <figure
      id="home-grid-preview"
      aria-label="Example of two questions branching from the same passage"
      class="rounded-xl border border-line bg-neutral"
    >
      <div class="rounded-t-xl bg-[radial-gradient(circle,var(--color-line)_1px,transparent_1px)] bg-[length:16px_16px] p-4 sm:p-6">
        <ol role="list" class="mx-auto max-w-md">
          <li class="rounded-lg border border-primary/35 bg-primary/19 px-4 py-2.5 text-primary">
            <p class="text-xs font-semibold">Starting topic</p>
            <p class="mt-0.5 font-semibold leading-6">{@topic}</p>
          </li>
          <li>
            <div aria-hidden="true" class="mx-auto h-4 w-px bg-strong-line"></div>
            <div
              id="home-grid-preview-answer"
              class="rounded-lg border border-line bg-base-100 px-4 py-3"
            >
              <p class="text-xs font-semibold text-muted-content">First answer</p>
              <p class="mt-1 text-pretty text-sm leading-6 text-base-content">
                In <cite>The Library of Babel</cite>, Borges imagines a library that holds <mark class="rounded-sm bg-warning/19 px-0.5 text-base-content">{@excerpt}</mark>, all written with the same alphabet.
              </p>
            </div>
          </li>
          <li>
            <div aria-hidden="true" class="mx-auto h-4 w-px bg-strong-line"></div>
            <div class="relative -mx-1.5">
              <div aria-hidden="true" class="absolute inset-x-1/4 top-0 border-t border-strong-line">
              </div>
              <ul
                role="list"
                aria-label="Questions from the highlighted passage"
                class="grid grid-cols-2"
              >
                <li class="flex min-w-0 flex-col px-1.5">
                  <div aria-hidden="true" class="mx-auto h-3 w-px bg-strong-line"></div>
                  <div
                    id="home-grid-preview-maths"
                    class="flex-1 rounded-lg border border-accent/35 bg-accent/12 px-2.5 py-2.5 text-accent sm:px-3"
                  >
                    <p class="text-xs font-semibold">Mathematics</p>
                    <p class="mt-0.5 text-pretty text-sm font-semibold leading-5">
                      Are some infinities bigger than others?
                    </p>
                  </div>
                </li>
                <li class="flex min-w-0 flex-col px-1.5">
                  <div aria-hidden="true" class="mx-auto h-3 w-px bg-strong-line"></div>
                  <div
                    id="home-grid-preview-internet"
                    class="flex-1 rounded-lg border border-info/35 bg-info/12 px-2.5 py-2.5 text-info sm:px-3"
                  >
                    <p class="text-xs font-semibold">The internet</p>
                    <p class="mt-0.5 text-pretty text-sm font-semibold leading-5">
                      Is the internet like the Library of Babel?
                    </p>
                  </div>
                </li>
              </ul>
            </div>
          </li>
        </ol>
      </div>
      <figcaption class="rounded-b-xl border-t border-line bg-base-100 px-4 py-1 sm:px-6">
        <.link
          id="home-example-grid-link"
          navigate={~p"/community"}
          data-analytics-event="community_clicked"
          data-analytics-location="home_grid_story"
          class="inline-flex min-h-11 items-center gap-1.5 rounded text-sm font-semibold text-primary underline decoration-primary/50 underline-offset-4 hover:text-primary focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
        >
          Browse community grids <.icon name="hero-arrow-right" class="h-3.5 w-3.5" />
        </.link>
      </figcaption>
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
        </div>
      </div>
    </figure>
    """
  end
end
