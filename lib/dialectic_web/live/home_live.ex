defmodule DialecticWeb.HomeLive do
  use DialecticWeb, :live_view

  alias DialecticWeb.LearningPreview

  @description "Ask about a whole AI answer or a single passage. Follow connected questions, organise notes in My Learning and share a conversation or a highlighted passage."

  @social_channels [
    %{
      id: "youtube",
      label: "YouTube",
      icon: "brand-youtube",
      url: "https://www.youtube.com/channel/UC5PU0sHtxIyvStCVFHoFE-g"
    },
    %{
      id: "instagram",
      label: "Instagram",
      icon: "brand-instagram",
      url: "https://instagram.com/rationalgrid.ai"
    },
    %{
      id: "tiktok",
      label: "TikTok",
      icon: "brand-tiktok",
      url: "https://tiktok.com/@rationalgrid"
    },
    %{
      id: "linkedin",
      label: "LinkedIn",
      icon: "brand-linkedin",
      url: "https://www.linkedin.com/company/112287990"
    },
    %{
      id: "facebook",
      label: "Facebook",
      icon: "brand-facebook",
      url: "https://facebook.com/1148559478344903"
    },
    %{
      id: "x",
      label: "X · Tom Berman",
      icon: "brand-twitter-x",
      url: "https://twitter.com/TJCBerman"
    }
  ]

  on_mount {DialecticWeb.UserAuth, :mount_current_user}

  defp community_examples(:dev) do
    [
      %{
        slug: "how-can-you-trust-experts-without-surrendering-you-2aa336",
        title: "How can you trust experts without surrendering your judgment?",
        username: "TomBers"
      },
      %{
        slug: "what-is-freedom-of-the-press-c97904",
        title: "What is freedom of the press?",
        username: "TomBers"
      },
      %{
        slug: "what-would-wittgenstein-make-of-language-models-a79fe8",
        title: "What would Wittgenstein make of language models?",
        username: "TomBers"
      }
    ]
  end

  defp community_examples(_env), do: Dialectic.Community.home_questions()

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     socket
     |> assign(
       og_image: DialecticWeb.Endpoint.url() <> ~p"/images/rationalgrid-social.png",
       page_title: "RationalGrid",
       json_ld: homepage_json_ld(),
       page_description: @description,
       social_channels: @social_channels,
       example_branch: "passage"
     )
     |> stream_configure(:questions, dom_id: &"home-question-#{&1.slug}")
     |> stream(:questions, community_examples(Application.fetch_env!(:dialectic, :env))),
     layout: false}
  end

  @impl true
  def handle_event("choose_branch", %{"branch" => branch}, socket)
      when branch in ["answer", "passage"] do
    {:noreply, assign(socket, :example_branch, branch)}
  end

  @impl true
  def handle_params(params, _url, socket) do
    if params["focus"] == "grid" || params["resume"] == "grid" || params["initial_prompt"] do
      creation_params =
        Map.take(params, ~w(initial_prompt resume collection)) |> Map.put("new", "true")

      {:noreply, push_navigate(socket, to: ~p"/my/learning?#{creation_params}")}
    else
      {:noreply, socket}
    end
  end

  @impl true
  def render(assigns) do
    ~H"""
    <Layouts.app flash={@flash}>
      <div id="home" class="min-h-screen bg-base-300 text-base-content antialiased">
        <section
          id="home-hero"
          class="relative isolate overflow-hidden border-b border-line bg-neutral text-base-content"
          aria-labelledby="home-hero-title"
        >
          <img
            id="home-hero-background"
            src={~p"/images/fractal-branching-tree-1280.webp"}
            srcset={
              "#{~p"/images/fractal-branching-tree-768.webp"} 768w, #{~p"/images/fractal-branching-tree-1280.webp"} 1280w, #{~p"/images/fractal-branching-tree-1536.webp"} 1536w"
            }
            sizes="100vw"
            alt=""
            width="1536"
            height="850"
            fetchpriority="high"
            decoding="async"
            class="absolute inset-0 -z-20 h-full w-full object-cover opacity-55 saturate-[1.15]"
            aria-hidden="true"
          />
          <div class="absolute inset-0 -z-10 bg-[linear-gradient(90deg,color-mix(in_oklab,_var(--color-neutral)_94%,_transparent)_0%,color-mix(in_oklab,_var(--color-neutral)_72%,_transparent)_48%,color-mix(in_oklab,_var(--color-neutral)_54%,_transparent)_100%)]">
          </div>
          <div
            aria-hidden="true"
            class="absolute inset-0 -z-10 bg-[radial-gradient(circle_at_78%_24%,color-mix(in_oklab,_var(--color-accent)_7%,_transparent),transparent_30%),radial-gradient(circle_at_18%_90%,color-mix(in_oklab,_var(--color-info)_5%,_transparent),transparent_34%),radial-gradient(circle_at_92%_86%,color-mix(in_oklab,_var(--color-warning)_3%,_transparent),transparent_24%)]"
          >
          </div>
          <div
            aria-hidden="true"
            class="absolute inset-x-0 bottom-0 h-1 bg-[linear-gradient(90deg,var(--color-primary),var(--color-accent),var(--color-warning))]"
          >
          </div>

          <div class="mx-auto grid w-full max-w-7xl items-center gap-9 px-5 py-10 sm:px-8 sm:py-14 lg:grid-cols-[minmax(0,0.95fr)_minmax(0,1.05fr)] lg:gap-12 lg:px-10 lg:py-16">
            <div class="max-w-4xl">
              <p class="flex items-center gap-3 text-xl font-semibold text-base-content">
                <img
                  id="home-hero-logo"
                  src={~p"/images/brandmark.svg"}
                  alt=""
                  width="36"
                  height="36"
                  class="h-9 w-9 shrink-0"
                />
                <span id="home-hero-brand">RationalGrid</span>
              </p>
              <h1
                id="home-hero-title"
                class="mt-5 text-balance font-serif text-4xl font-semibold leading-[1.06] tracking-tight text-base-content sm:text-5xl xl:text-6xl"
              >
                AI conversations <span class="text-primary">you can build on.</span>
              </h1>
              <p
                id="home-hero-subheading"
                class="mt-5 max-w-lg text-pretty text-base leading-7 text-base-content sm:text-lg sm:leading-8"
              >
                Ask about a whole answer or select a passage. Your follow-ups form a grid that maps the conversation. Return to any branch, take it further or share it with someone else.
              </p>
              <div
                id="start-here"
                class="mt-7 flex scroll-mt-24 flex-wrap items-center gap-x-5 gap-y-2"
              >
                <.link
                  id={
                    if(@current_user, do: "home-hero-start-grid-link", else: "home-hero-sign-up-link")
                  }
                  href={start_grid_path(@current_user)}
                  navigate={if @current_user, do: start_grid_path(@current_user)}
                  data-preserve-auth-return="false"
                  data-analytics-event={
                    if @current_user, do: "start_grid_clicked", else: "sign_up_cta_clicked"
                  }
                  data-analytics-location="home_hero"
                  class="daisy-btn daisy-btn-accent daisy-btn-lg px-5 text-base focus-visible:outline-primary"
                >
                  {if @current_user, do: "New private grid", else: "Create a free account"}
                  <.icon name="hero-arrow-right" class="h-4 w-4" />
                </.link>
                <.link
                  :if={!@current_user}
                  id="home-hero-community"
                  navigate={~p"/community"}
                  data-analytics-event="community_clicked"
                  data-analytics-location="home_hero"
                  class="inline-flex min-h-11 items-center gap-2 rounded text-base font-semibold text-primary hover:underline focus-visible:outline-primary"
                >
                  Explore Community <.icon name="hero-arrow-right" class="size-4" />
                </.link>
                <.link
                  :if={@current_user}
                  id="home-hero-learning"
                  navigate={~p"/my/learning"}
                  class="inline-flex min-h-11 items-center gap-2 rounded text-base font-semibold text-primary hover:underline focus-visible:outline-primary"
                >
                  Open My Learning <.icon name="hero-arrow-right" class="size-4" />
                </.link>
              </div>
              <p
                :if={!@current_user}
                id="home-privacy"
                class="mt-3 flex items-center gap-2 text-sm text-muted-content"
              >
                <.icon name="hero-lock-closed" class="size-4 shrink-0" />
                Your first grid starts private. You choose what to share.
              </p>
            </div>

            <LearningPreview.grid branch={@example_branch} />
          </div>
        </section>

        <section id="home-grid-story" aria-labelledby="home-explore-title" class="scroll-mt-16">
          <div class="mx-auto grid w-full max-w-6xl gap-6 px-5 py-10 sm:px-8 sm:py-14 md:grid-cols-[minmax(0,1fr)_minmax(0,1.35fr)] md:gap-y-0 lg:gap-x-16">
            <div class="md:self-end">
              <h2
                id="home-explore-title"
                class="text-balance font-serif text-3xl font-semibold leading-tight tracking-tight sm:text-5xl"
              >
                What would you ask next?
              </h2>
              <p class="mt-4 max-w-prose text-pretty text-base leading-7 text-base-content">
                Read one path in Document view. Switch to Grid view to see how the ideas connect. Try a thinking tool when you want a different angle.
              </p>
            </div>
            <div
              id="home-tour"
              class="min-w-0 md:col-start-2 md:row-span-2 md:row-start-1 md:self-center"
            >
              <p class="mb-3 text-sm font-semibold text-primary">Watch a conversation take shape</p>
              <div class="rounded-xl border border-line bg-neutral p-2 sm:p-3">
                <div
                  id="home-example-video"
                  class="relative aspect-video w-full overflow-hidden bg-neutral"
                  phx-hook="YouTubeFacade"
                  phx-update="ignore"
                  data-video-id="nZOqbspGPfY"
                  data-video-title="RationalGrid product video"
                >
                  <img
                    src={~p"/images/rationalgrid-video-preview-768.webp"}
                    srcset={
                    "#{~p"/images/rationalgrid-video-preview-768.webp"} 768w, #{~p"/images/rationalgrid-video-preview.webp"} 1280w"
                  }
                    sizes="(min-width: 1280px) 568px, (min-width: 1024px) 45vw, 100vw"
                    alt=""
                    width="768"
                    height="432"
                    class="h-full w-full object-cover"
                    loading="lazy"
                    decoding="async"
                  />
                  <button
                    id="home-example-video-play"
                    type="button"
                    class="daisy-btn daisy-btn-ghost h-auto whitespace-normal absolute inset-0 flex items-center justify-center bg-neutral/30 text-base-content transition hover:bg-neutral/45 focus-visible:outline-hidden focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-primary"
                    aria-label="Play RationalGrid product video"
                  >
                    <span class="flex h-16 w-16 items-center justify-center rounded-full bg-primary/19 text-base-content shadow-xl transition hover:scale-105">
                      <.icon name="hero-play-solid" class="ml-1 h-8 w-8" />
                    </span>
                  </button>
                </div>
              </div>
            </div>
            <div class="md:self-start">
              <ul id="home-exploration-tools" role="list" class="space-y-2 md:mt-5">
                <%= for {key, prompt} <- [
                  {"clarify", "What does “every possible book” mean?"},
                  {"what_if", "What if the library had a perfect catalogue?"},
                  {"related_ideas", "How is the internet like Borges’s library?"}
                ] do %>
                  <% control = ThinkingTools.control(key) %>
                  <li>
                    <.link
                      id={"home-tool-#{key}"}
                      href={ThinkingTools.href(key)}
                      class="flex min-h-11 items-center gap-3 rounded-lg border border-line bg-base-100 px-3 py-2 hover:border-primary hover:bg-base-200 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
                    >
                      <ThinkingTools.tool_icon name={control.icon} tone={control.tone} />
                      <span class="min-w-0 flex-1">
                        <span class="block text-sm font-semibold">{control.label}</span>
                        <span class="block text-pretty text-sm leading-5 text-muted-content">{prompt}</span>
                      </span>
                      <.icon name="hero-chevron-right" class="h-4 w-4 shrink-0 text-primary" />
                    </.link>
                  </li>
                <% end %>
              </ul>
              <.link
                id="home-guide-thinking"
                href={ThinkingTools.href("learning_plan")}
                class="mt-4 flex items-start gap-3 rounded-lg bg-primary/10 p-3 hover:bg-primary/15 focus-visible:outline-primary"
              >
                <.icon name="hero-academic-cap" class="mt-0.5 size-5 shrink-0 text-primary" />
                <span class="text-sm leading-6">
                  <span class="block font-semibold text-primary">Guide my thinking</span>
                  Turn this on when asking a question to get a learning plan with suggested follow-ups.
                </span>
              </.link>
              <.link
                id="home-thinking-tools-link"
                navigate={~p"/features/thinking-tools"}
                class="mt-3 inline-flex min-h-11 items-center rounded text-sm font-semibold text-primary underline decoration-primary/50 underline-offset-4 hover:text-primary focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-primary"
              >
                See all thinking tools
              </.link>
            </div>
          </div>
        </section>

        <section
          id="home-learning-story"
          class="border-t border-accent/35 bg-base-200"
          aria-labelledby="home-learning-title"
        >
          <div class="mx-auto grid w-full max-w-6xl items-center gap-7 px-5 py-10 sm:px-8 sm:py-14 md:grid-cols-2 lg:gap-16">
            <div>
              <h2
                id="home-learning-title"
                class="text-balance font-serif text-3xl font-semibold leading-tight tracking-tight sm:text-5xl"
              >
                Pick up where you left off
              </h2>
              <div class="mt-5 space-y-4">
                <div
                  :for={
                    {id, icon, title, description} <- [
                      {"home-recall", "hero-bookmark", "Save the part that matters",
                       "Bookmark an answer or highlight a passage. Add a private note about why you saved it or what you still want to ask."},
                      {"home-learning-organise", "hero-folder", "Collect ideas across conversations",
                       "Use topics to find related grids. In Unfiled, select several grids and put them in a collection or folder for your project."},
                      {"home-learning-search", "hero-magnifying-glass", "Find your way back",
                       "Continue from your last reading position in My Learning, or search your answers, highlights and notes to reopen a passage in context."}
                    ]
                  }
                  class="flex items-start gap-3"
                >
                  <span class="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-accent/12 text-accent">
                    <.icon name={icon} class="size-4" />
                  </span>
                  <div>
                    <h3 class="font-semibold leading-6">{title}</h3>
                    <p
                      id={id}
                      class="mt-1 max-w-prose text-pretty text-sm leading-6 text-muted-content"
                    >
                      {description}
                    </p>
                  </div>
                </div>
              </div>
              <div class="mt-2 flex flex-wrap items-center gap-x-4">
                <.link
                  :if={@current_user}
                  id="home-my-learning-link"
                  navigate={~p"/my/learning"}
                  class="inline-flex min-h-11 items-center gap-2 rounded text-sm font-semibold text-primary underline decoration-primary/50 underline-offset-4 hover:text-primary focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-primary"
                >
                  Open My Learning <.icon name="hero-arrow-right" class="h-4 w-4" />
                </.link>
                <.link
                  :if={!@current_user}
                  id="home-start-learning-link"
                  href={start_grid_path(@current_user)}
                  data-preserve-auth-return="false"
                  data-analytics-event="sign_up_cta_clicked"
                  data-analytics-location="home_learning_story"
                  class="inline-flex min-h-11 items-center rounded text-sm font-semibold text-primary underline decoration-primary/50 underline-offset-4 hover:text-primary focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-primary"
                >
                  Start your first grid <.icon name="hero-arrow-right" class="h-4 w-4" />
                </.link>
              </div>
            </div>

            <LearningPreview.library />
          </div>
        </section>

        <section
          id="home-community-story"
          aria-labelledby="home-community-title"
          class="border-t border-line"
        >
          <div class="mx-auto grid w-full max-w-6xl items-center gap-7 px-5 py-10 sm:px-8 sm:py-14 md:grid-cols-2 lg:gap-16">
            <div>
              <h2
                id="home-community-title"
                class="text-balance font-serif text-3xl font-semibold leading-tight tracking-tight sm:text-5xl"
              >
                Start with someone else’s question
              </h2>
              <p class="mt-4 max-w-prose text-pretty leading-7">
                Explore public conversations in Community. Follow a branch that interests you, save a passage or join an open discussion with your own question.
              </p>
              <.link
                id="home-example-grid-link"
                navigate={~p"/community"}
                data-analytics-event="community_clicked"
                data-analytics-location="home_community"
                class="mt-4 inline-flex min-h-11 items-center gap-2 rounded text-base font-semibold text-primary hover:underline focus-visible:outline-primary"
              >
                Explore Community <.icon name="hero-arrow-right" class="size-4" />
              </.link>
            </div>
            <div class="min-w-0">
              <div id="home-community-questions" phx-update="stream" class="divide-y divide-line">
                <.link
                  :for={{id, question} <- @streams.questions}
                  id={id}
                  href={"https://rationalgrid.ai" <> graph_path(question, "1", community: ~p"/community")}
                  class="group flex min-h-12 items-center justify-between gap-4 rounded-sm py-4 hover:text-primary focus-visible:outline-primary"
                >
                  <span class="min-w-0">
                    <span class="block font-serif text-xl font-medium leading-snug wrap-anywhere">{question.title}</span>
                    <span
                      :if={question.username not in [nil, ""]}
                      class="mt-1 block text-sm text-muted-content wrap-anywhere"
                    >Started by {question.username}</span>
                  </span>
                  <.icon name="hero-arrow-up-right" class="size-4 shrink-0 text-primary" />
                </.link>
              </div>
              <p
                id="home-share"
                class="mt-3 flex items-start gap-3 rounded-lg bg-base-100 p-4 text-sm leading-6"
              >
                <.icon name="hero-share" class="mt-1 size-4 shrink-0 text-primary" />
                <span><strong class="block font-semibold">Share your own thinking</strong>Send a link to a grid or a highlighted passage. You can also make a grid public so others can discover it in Community. Your notes stay private.</span>
              </p>
            </div>
          </div>
        </section>

        <footer id="home-footer" class="border-t border-line bg-neutral text-base-content">
          <div class="mx-auto flex w-full max-w-6xl flex-wrap items-center justify-between gap-x-5 gap-y-1 px-5 py-3 sm:px-8">
            <p class="text-sm text-muted-content">Free and not-for-profit.</p>
            <nav aria-label="About and help" class="flex flex-wrap items-center gap-x-4 text-sm">
              <.link
                id="home-footer-guide-link"
                navigate={~p"/intro/how"}
                class="inline-flex min-h-11 items-center hover:underline"
              >Guide</.link>
              <.link
                id="home-footer-about-link"
                navigate={~p"/about"}
                class="inline-flex min-h-11 items-center hover:underline"
              >About</.link>
              <.link
                id="home-footer-ai-link"
                navigate={~p"/intro/ai#faqs"}
                class="inline-flex min-h-11 items-center hover:underline"
              >FAQs</.link>
              <.link
                id="home-ai-assistants-link"
                navigate={~p"/features/ai-assistants"}
                class="inline-flex min-h-11 items-center hover:underline"
              >AI assistants</.link>
              <.link
                id="home-footer-comparisons-link"
                href={~p"/compare"}
                class="inline-flex min-h-11 items-center hover:underline"
              >Comparisons</.link>
              <.link
                id="home-footer-contact-link"
                href="mailto:hello@rationalgrid.ai"
                class="inline-flex min-h-11 items-center hover:underline"
              >Contact</.link>
            </nav>
            <nav
              id="home-social-links"
              aria-label="Follow RationalGrid"
              class="flex flex-wrap items-center gap-0.5"
            >
              <.link
                :for={channel <- @social_channels}
                id={"home-social-#{channel.id}"}
                href={channel.url}
                target="_blank"
                rel="noopener noreferrer"
                title={channel.label}
                aria-label={"#{channel.label} (opens in a new tab)"}
                data-analytics-event="social_channel_clicked"
                data-analytics-location="home_social_proof"
                data-analytics-channel={channel.id}
                class="inline-flex h-11 w-11 items-center justify-center rounded-md hover:bg-neutral hover:text-base-content focus-visible:outline-2 focus-visible:outline-primary"
              >
                <.icon name={channel.icon} class="h-4 w-4" />
              </.link>
            </nav>
          </div>
        </footer>
      </div>
    </Layouts.app>
    """
  end

  defp homepage_json_ld do
    base_url = DialecticWeb.Endpoint.url()
    organization_id = base_url <> "/#organization"
    product_id = base_url <> "/#product"

    Jason.encode!(%{
      "@context" => "https://schema.org",
      "@graph" => [
        %{
          "@type" => "Organization",
          "@id" => organization_id,
          "name" => "RationalGrid",
          "url" => base_url,
          "logo" => base_url <> ~p"/images/brandmark.svg",
          "description" =>
            "RationalGrid is a free, not-for-profit project for thinking and learning.",
          "sameAs" => ["https://github.com/TomBers/dialectic"]
        },
        %{
          "@type" => "SoftwareApplication",
          "@id" => product_id,
          "name" => "RationalGrid",
          "url" => base_url,
          "image" => base_url <> ~p"/images/rationalgrid-social.png",
          "description" => @description,
          "applicationCategory" => "EducationalApplication",
          "operatingSystem" => "Web",
          "isAccessibleForFree" => true,
          "brand" => %{"@id" => organization_id},
          "offers" => %{
            "@type" => "Offer",
            "url" => base_url,
            "price" => "0.00",
            "priceCurrency" => "USD",
            "availability" => "https://schema.org/InStock"
          }
        }
      ]
    })
  end
end
