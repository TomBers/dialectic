defmodule DialecticWeb.HomeLive do
  use DialecticWeb, :live_view

  alias DialecticWeb.LearningPreview

  @description "Turn a question into a map of ideas. Clarify terms, check sources and make connections, then save what you learn in My Learning or share it with others."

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

  @impl true
  def mount(_params, _session, socket) do
    {:ok,
     assign(socket,
       og_image: DialecticWeb.Endpoint.url() <> ~p"/images/rationalgrid-social.png",
       page_title: "RationalGrid",
       json_ld: homepage_json_ld(),
       page_description: @description,
       social_channels: @social_channels
     ), layout: false}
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
          class="relative isolate min-h-[72svh] overflow-hidden border-b border-line bg-neutral text-base-content sm:min-h-[78svh]"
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

          <div class="mx-auto grid min-h-[72svh] w-full max-w-7xl items-center gap-12 px-5 py-16 sm:min-h-[78svh] sm:px-8 lg:grid-cols-2 lg:items-center lg:px-10">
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
                <span id="home-hero-descriptor" class="text-sm font-normal text-primary">
                  Your AI workshop
                </span>
              </p>
              <h1
                id="home-hero-title"
                class="mt-7 text-4xl font-semibold leading-[1.08] tracking-[-0.035em] text-base-content sm:text-5xl xl:text-6xl"
              >
                Learn today. <span class="text-primary">Remember tomorrow.</span>
              </h1>
              <p id="home-hero-subheading" class="mt-6 max-w-xl text-lg leading-8 text-base-content">
                Go beyond easy answers and arguments that hide behind jargon. Explore ideas in depth, remember what you learn, and share your thinking with others.
              </p>
              <div id="start-here" class="mt-7 scroll-mt-24">
                <.link
                  id={
                    if(@current_user, do: "home-hero-start-grid-link", else: "home-hero-sign-up-link")
                  }
                  href={start_grid_path(@current_user)}
                  data-preserve-auth-return="false"
                  data-analytics-event={
                    if @current_user, do: "start_grid_clicked", else: "sign_up_cta_clicked"
                  }
                  data-analytics-location="home_hero"
                  class="daisy-btn daisy-btn-accent daisy-btn-lg px-5 text-base focus-visible:outline-primary"
                >
                  {if @current_user, do: "Create a grid", else: "Create a free account"}
                  <.icon name="hero-arrow-right" class="h-4 w-4" />
                </.link>
              </div>
            </div>

            <div id="home-hero-tour" class="min-w-0">
              <p class="mb-3 text-sm font-semibold text-primary">See how RationalGrid works</p>
              <div class="border border-line bg-neutral p-2 shadow-2xl sm:p-3">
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
                    loading="eager"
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
          </div>
        </section>

        <section id="home-grid-story" aria-labelledby="home-explore-title" class="scroll-mt-16">
          <div class="mx-auto grid w-full max-w-6xl gap-6 px-5 py-10 sm:px-8 sm:py-14 md:grid-cols-[minmax(0,1fr)_minmax(0,1.35fr)] md:gap-y-0 lg:gap-x-16">
            <div class="md:self-end">
              <h2
                id="home-explore-title"
                class="text-balance font-serif text-3xl font-semibold leading-tight tracking-tight sm:text-5xl"
              >
                Explore a question
              </h2>
              <p class="mt-4 max-w-prose text-pretty text-base leading-7 text-base-content">
                Select a phrase in an answer and follow the questions it raises. The grid keeps each branch connected to the passage that sparked it.
              </p>
            </div>
            <div class="md:col-start-2 md:row-span-2 md:row-start-1 md:self-center">
              <LearningPreview.grid />
            </div>
            <div class="md:self-start">
              <ul id="home-exploration-tools" role="list" class="space-y-2 md:mt-5">
                <%= for {key, prompt} <- [
                  {"clarify", "What does ‘infinite’ mean here?"},
                  {"what_if", "What if the books had no fixed length?"},
                  {"related_ideas", "Which other stories explore infinity?"}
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
                id="home-thinking-tools-link"
                href={~p"/features/thinking-tools"}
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
                Keep what you learn
              </h2>
              <div class="mt-5 space-y-4">
                <div class="flex items-start gap-3">
                  <span class="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-primary/12 text-primary">
                    <.icon name="hero-folder" class="size-4" />
                  </span>
                  <div>
                    <h3 class="font-semibold leading-6">Organise by topic or project</h3>
                    <p
                      id="home-learning-organise"
                      class="mt-1 max-w-prose text-pretty text-sm leading-6 text-base-content"
                    >
                      Grid tags become Topics in My Learning. Build your own Collections and folders to organise a subject or project your way.
                    </p>
                  </div>
                </div>
                <div class="flex items-start gap-3">
                  <span class="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-info/12 text-info">
                    <.icon name="hero-magnifying-glass" class="size-4" />
                  </span>
                  <div>
                    <h3 class="font-semibold leading-6">Find the passage you remember</h3>
                    <p
                      id="home-learning-search"
                      class="mt-1 max-w-prose text-pretty text-sm leading-6 text-base-content"
                    >
                      Search across My Learning or within a collection. Find matches in grid titles, answers, sources and highlights, then open them in context.
                    </p>
                  </div>
                </div>
                <div class="flex items-start gap-3">
                  <span class="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-warning/12 text-warning">
                    <.icon name="hero-bookmark" class="size-4" />
                  </span>
                  <div>
                    <h3 class="font-semibold leading-6">Revisit what you saved</h3>
                    <p
                      id="home-recall"
                      class="mt-1 max-w-prose text-pretty text-sm leading-6 text-base-content"
                    >
                      Bookmark an answer or highlight a passage. A few days later, explain an idea from memory and reopen what you saved to check it.
                    </p>
                  </div>
                </div>
                <div class="flex items-start gap-3">
                  <span class="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-accent/19 text-accent">
                    <.icon name="hero-share" class="size-4" />
                  </span>
                  <div>
                    <h3 class="font-semibold leading-6">Share what you found</h3>
                    <p
                      id="home-share"
                      class="mt-1 max-w-prose text-pretty text-sm leading-6 text-base-content"
                    >
                      Send someone a link to a grid or a highlighted passage. Make a grid public to let others discover it in Community.
                    </p>
                  </div>
                </div>
              </div>
              <div class="mt-2 flex flex-wrap items-center gap-x-4">
                <.link
                  :if={@current_user}
                  id="home-my-learning-link"
                  href={~p"/my/learning"}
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

        <footer id="home-footer" class="border-t border-line bg-neutral text-base-content">
          <div class="mx-auto flex w-full max-w-6xl flex-wrap items-center justify-between gap-x-5 gap-y-1 px-5 py-3 sm:px-8">
            <p class="text-sm text-muted-content">Free and not-for-profit.</p>
            <nav aria-label="About and help" class="flex flex-wrap items-center gap-x-4 text-sm">
              <.link
                id="home-footer-guide-link"
                href={~p"/intro/how"}
                class="inline-flex min-h-11 items-center hover:underline"
              >Guide</.link>
              <.link
                id="home-footer-about-link"
                navigate={~p"/about"}
                class="inline-flex min-h-11 items-center hover:underline"
              >About</.link>
              <.link
                id="home-footer-ai-link"
                href={~p"/intro/ai#faqs"}
                class="inline-flex min-h-11 items-center hover:underline"
              >FAQs</.link>
              <.link
                id="home-ai-assistants-link"
                href={~p"/features/ai-assistants"}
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
