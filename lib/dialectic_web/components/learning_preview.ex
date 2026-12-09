defmodule DialecticWeb.LearningPreview do
  use DialecticWeb, :html

  @question "Does AI make us better thinkers?"
  @answer_title "AI and independent thinking"
  @excerpt "a substitute for mental effort or a catalyst for deeper inquiry"

  def grid(assigns) do
    assigns = assign(assigns, question: @question, answer_title: @answer_title, excerpt: @excerpt)

    ~H"""
    <figure
      id="home-grid-preview"
      aria-label="Example grid showing a question, an answer and two connected branches"
      class="mt-4 rounded-xl border border-slate-700 bg-slate-900 p-3 text-slate-950 sm:p-5"
    >
      <div class="mx-auto max-w-xs rounded-lg border border-teal-600/70 bg-teal-950 px-3 py-2.5 text-center text-sm font-semibold leading-5 text-teal-50">
        {@question}
      </div>
      <div aria-hidden="true" class="mx-auto h-3 w-px bg-slate-500"></div>
      <div class="mx-auto max-w-xs rounded-lg border border-slate-300 bg-white px-3 py-2.5 text-sm leading-5">
        <div class="flex items-center justify-between gap-2 text-xs font-semibold text-slate-600">
          <p>AI answer</p>
          <span class="text-teal-800">
            <.icon name="hero-bookmark-solid" class="h-4 w-4" />
            <span class="sr-only">Bookmarked</span>
          </span>
        </div>
        <p id="home-grid-preview-answer" class="mt-0.5 font-semibold">{@answer_title}</p>
        <p class="mt-1.5 text-sm leading-5">
          It depends on whether we use AI as <mark class="bg-amber-100 text-slate-800">{@excerpt}</mark>.
        </p>
      </div>
      <div aria-hidden="true" class="mx-auto h-3 w-px bg-slate-500"></div>
      <div class="relative -mx-1 grid grid-cols-2">
        <div aria-hidden="true" class="absolute inset-x-1/4 top-0 border-t border-slate-500"></div>
        <div class="flex flex-col px-1 sm:px-2">
          <div aria-hidden="true" class="mx-auto h-3 w-px bg-slate-500"></div>
          <div class="flex-1 rounded-lg border border-emerald-200 bg-emerald-50 px-3 py-2.5">
            <p class="text-xs font-semibold text-emerald-800">Supporting view</p>
            <p class="mt-0.5 text-sm font-medium leading-5">
              AI can free up time for harder thinking.
            </p>
          </div>
        </div>
        <div class="flex flex-col px-1 sm:px-2">
          <div aria-hidden="true" class="mx-auto h-3 w-px bg-slate-500"></div>
          <div class="flex-1 rounded-lg border border-rose-200 bg-rose-50 px-3 py-2.5">
            <p class="text-xs font-semibold text-rose-800">Counterpoint</p>
            <p class="mt-0.5 text-sm font-medium leading-5">
              Handing over basic tasks can mean less practice.
            </p>
          </div>
        </div>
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
      class="rounded-xl border border-stone-300 bg-white"
    >
      <figcaption class="flex items-center gap-2 rounded-t-xl border-b border-stone-200 bg-stone-50 px-4 py-3 text-sm font-semibold sm:px-5">
        <.icon name="hero-folder" class="h-4 w-4 text-teal-800" /> My Learning
        <.icon name="hero-chevron-right" class="h-3.5 w-3.5 text-slate-500" />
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
