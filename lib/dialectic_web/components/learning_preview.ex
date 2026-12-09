defmodule DialecticWeb.LearningPreview do
  use DialecticWeb, :html

  @question "Does AI make us better thinkers?"
  @answer_title "AI and independent thinking"
  @excerpt "explain the reasoning on your own"

  @branches [
    %{
      tool: "Clarify Terms",
      icon: "hero-light-bulb",
      colour: "border-amber-300 bg-amber-100",
      text: "Here, ‘better thinking’ means reasoning you can explain and apply."
    },
    %{
      tool: "Source Check",
      icon: "hero-magnifying-glass",
      colour: "border-sky-300 bg-sky-100",
      text: "Which studies test unaided recall after AI use?"
    },
    %{
      tool: "What If",
      icon: "hero-question-mark-circle",
      colour: "border-rose-300 bg-rose-100",
      text: "What if AI only gave hints?"
    },
    %{
      tool: "Related ideas",
      icon: "hero-link",
      colour: "border-emerald-300 bg-emerald-100",
      text: "How does a tutor use hints to help someone work through a problem?"
    }
  ]

  def grid(assigns) do
    assigns =
      assign(assigns,
        question: @question,
        answer_title: @answer_title,
        excerpt: @excerpt,
        branches: Enum.with_index(@branches)
      )

    ~H"""
    <figure
      id="home-grid-preview"
      aria-describedby="home-grid-preview-description"
      class="rounded-2xl border border-slate-700 bg-slate-900 bg-[radial-gradient(circle,#334155_1px,transparent_1px)] bg-[length:16px_16px] p-3 text-slate-950 sm:p-5"
    >
      <figcaption class="mx-auto max-w-sm rounded-lg border border-teal-200 bg-teal-300 px-3 py-2 text-center text-balance text-sm font-semibold leading-5 text-teal-950">
        {@question}
      </figcaption>
      <p id="home-grid-preview-description" class="sr-only">
        An example question leads to a first explanation and four branches. The What If and Related ideas branches come together in a synthesis.
      </p>
      <div aria-hidden="true" class="mx-auto h-3 w-px bg-slate-400"></div>
      <div class="mx-auto max-w-sm rounded-lg border border-slate-300 bg-white px-3 py-2 text-sm leading-5">
        <div class="flex items-center justify-between gap-2 text-xs font-semibold text-slate-600">
          <p>First explanation</p>
          <span class="text-teal-800">
            <.icon name="hero-bookmark-solid" class="h-4 w-4" />
            <span class="sr-only">Bookmarked</span>
          </span>
        </div>
        <p id="home-grid-preview-answer" class="mt-0.5 font-semibold">{@answer_title}</p>
        <p class="mt-1 text-pretty text-sm leading-5 text-slate-700">
          AI can improve your answer. What you learn shows up later, when you can <mark class="bg-amber-100 text-slate-800">{@excerpt}</mark>.
        </p>
      </div>
      <div aria-hidden="true" class="mx-auto h-3 w-px bg-slate-400"></div>
      <ul id="home-grid-preview-branches" role="list" class="grid grid-cols-2 gap-x-6 gap-y-2">
        <li :for={{branch, index} <- @branches} class="relative min-w-0">
          <span
            aria-hidden="true"
            class={[
              "absolute top-1/2 w-3 border-t border-slate-400",
              if(rem(index, 2) == 0, do: "left-full", else: "right-full")
            ]}
          ></span>
          <span
            :if={rem(index, 2) == 0}
            aria-hidden="true"
            class={[
              "absolute left-[calc(100%_+_0.75rem)] top-0 border-l border-slate-400",
              if(index == 0, do: "-bottom-2", else: "h-1/2")
            ]}
          ></span>
          <div class={["h-full rounded-lg border px-2.5 py-2 sm:px-3", branch.colour]}>
            <p class="flex items-start gap-1.5 text-xs font-semibold leading-4 text-slate-950">
              <.icon name={branch.icon} class="mt-px h-3.5 w-3.5 shrink-0" />
              {branch.tool}
            </p>
            <p class="mt-1 text-pretty text-sm leading-5 text-slate-800">{branch.text}</p>
          </div>
        </li>
      </ul>
      <div aria-hidden="true" class="mx-[calc(25%_-_0.375rem)] h-3 border-x border-b border-slate-400">
      </div>
      <div aria-hidden="true" class="mx-auto h-2 w-px bg-slate-400"></div>
      <div
        id="home-grid-preview-synthesis"
        class="mx-auto max-w-sm rounded-lg border border-violet-300 bg-violet-200 px-3 py-2"
      >
        <p class="flex items-center gap-1.5 text-xs font-semibold text-violet-900">
          <.icon name="hero-arrows-pointing-in" class="h-3.5 w-3.5" /> Synthesis
        </p>
        <p class="mt-1 text-pretty text-sm leading-5 text-slate-800">
          A good hint gives you a next step and leaves you room to work it out.
        </p>
      </div>
    </figure>
    """
  end

  def library(assigns) do
    assigns = assign(assigns, question: @question, answer_title: @answer_title, excerpt: @excerpt)

    ~H"""
    <figure
      id="home-library-preview"
      aria-label="Example collection with a saved grid, bookmark and highlight"
      class="rounded-xl border border-indigo-200 bg-white"
    >
      <figcaption class="flex flex-wrap items-center gap-2 rounded-t-xl border-b border-indigo-200 bg-indigo-100 px-4 py-3 text-sm font-semibold sm:px-5">
        <.icon name="hero-folder" class="h-4 w-4 text-indigo-900" /> My Learning
        <.icon name="hero-chevron-right" class="h-3.5 w-3.5 text-slate-600" />
        <span class="font-normal text-slate-700">AI and learning collection</span>
      </figcaption>
      <div class="px-4 py-4 sm:px-5">
        <p class="font-serif text-lg font-semibold leading-6">{@question}</p>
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
