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
      class="rounded-xl border border-slate-800 bg-slate-900"
    >
      <div class="rounded-t-xl bg-[radial-gradient(circle,#334155_1px,transparent_1px)] bg-[length:16px_16px] p-4 sm:p-6">
        <ol role="list" class="mx-auto max-w-md">
          <li class="rounded-lg border border-teal-300 bg-teal-200 px-4 py-2.5 text-teal-950">
            <p class="text-xs font-semibold">Starting topic</p>
            <p class="mt-0.5 font-semibold leading-6">{@topic}</p>
          </li>
          <li>
            <div aria-hidden="true" class="mx-auto h-4 w-px bg-slate-400"></div>
            <div
              id="home-grid-preview-answer"
              class="rounded-lg border border-slate-200 bg-white px-4 py-3"
            >
              <p class="text-xs font-semibold text-slate-600">First answer</p>
              <p class="mt-1 text-pretty text-sm leading-6 text-slate-900">
                In <cite>The Library of Babel</cite>, Borges imagines a library that holds <mark class="rounded-sm bg-amber-200 px-0.5 text-slate-950">{@excerpt}</mark>, all written with the same alphabet.
              </p>
            </div>
          </li>
          <li>
            <div aria-hidden="true" class="mx-auto h-4 w-px bg-slate-400"></div>
            <div class="relative -mx-1.5">
              <div aria-hidden="true" class="absolute inset-x-1/4 top-0 border-t border-slate-400">
              </div>
              <ul
                role="list"
                aria-label="Questions from the highlighted passage"
                class="grid grid-cols-2"
              >
                <li class="flex min-w-0 flex-col px-1.5">
                  <div aria-hidden="true" class="mx-auto h-3 w-px bg-slate-400"></div>
                  <div
                    id="home-grid-preview-maths"
                    class="flex-1 rounded-lg border border-violet-200 bg-violet-100 px-2.5 py-2.5 text-violet-950 sm:px-3"
                  >
                    <p class="text-xs font-semibold">Mathematics</p>
                    <p class="mt-0.5 text-pretty text-sm font-semibold leading-5">
                      Are some infinities bigger than others?
                    </p>
                  </div>
                </li>
                <li class="flex min-w-0 flex-col px-1.5">
                  <div aria-hidden="true" class="mx-auto h-3 w-px bg-slate-400"></div>
                  <div
                    id="home-grid-preview-internet"
                    class="flex-1 rounded-lg border border-sky-200 bg-sky-100 px-2.5 py-2.5 text-sky-950 sm:px-3"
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
      <figcaption class="rounded-b-xl border-t border-stone-200 bg-white px-4 py-1 sm:px-6">
        <.link
          id="home-example-grid-link"
          href="https://rationalgrid.ai/g/borges-and-infinity-9d9c28/graph?node=1"
          data-analytics-event="case_study_clicked"
          data-analytics-location="home_grid_story"
          class="inline-flex min-h-11 items-center gap-1.5 rounded text-sm font-semibold text-teal-900 underline decoration-teal-800/50 underline-offset-4 hover:text-teal-950 focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-teal-800"
        >
          Open the Borges grid <.icon name="hero-arrow-up-right" class="h-3.5 w-3.5" />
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
      aria-label="Example collection with a saved grid, bookmark and highlight"
      class="rounded-xl border border-indigo-200 bg-white"
    >
      <figcaption class="flex flex-wrap items-center gap-2 rounded-t-xl border-b border-indigo-200 bg-indigo-100 px-4 py-3 text-sm font-semibold sm:px-5">
        <.icon name="hero-folder" class="h-4 w-4 text-indigo-900" /> My Learning
        <.icon name="hero-chevron-right" class="h-3.5 w-3.5 text-slate-600" />
        <span class="font-normal text-slate-700">Literature and maths collection</span>
      </figcaption>
      <div class="px-4 py-4 sm:px-5">
        <p class="font-serif text-lg font-semibold leading-6">{@topic}</p>
        <div
          id="home-preview-bookmark"
          class="mt-2 flex items-center gap-2 text-sm leading-5 text-teal-900"
        >
          <.icon name="hero-bookmark" class="h-4 w-4 shrink-0" />
          <span><span class="sr-only">Bookmark</span>{@answer_title}</span>
        </div>
        <blockquote
          id="home-preview-highlight"
          class="mt-2 border-l-2 border-amber-400 bg-amber-50 px-3 py-1.5 text-sm leading-5 text-slate-700"
        >
          <span class="sr-only">Highlighted passage</span>
          {@excerpt}
        </blockquote>
      </div>
    </figure>
    """
  end
end
