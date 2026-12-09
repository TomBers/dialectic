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
      <div id="home" class="min-h-screen bg-[#f4f1e9] text-slate-950 antialiased">
        <section
          id="home-hero"
          class="bg-slate-950 text-white"
          aria-labelledby="home-hero-title"
        >
          <div class="mx-auto grid w-full max-w-6xl items-center gap-8 px-5 py-10 sm:px-8 md:grid-cols-[minmax(0,1.2fr)_minmax(0,1fr)] md:py-14 lg:gap-12 lg:py-16">
            <div class="min-w-0">
              <h1
                id="home-hero-title"
                class="text-[clamp(2.125rem,1.25rem+3.125vw,4.125rem)] font-semibold leading-[1.04] tracking-tight"
              >
                <span class="block">Ask a question.</span>
                <span class="block text-teal-200">See where it leads.</span>
              </h1>
              <p
                id="home-hero-subheading"
                class="mt-4 max-w-sm text-pretty text-lg leading-7 text-slate-200"
              >
                Get an answer from AI, then turn it into a map of ideas you can explore and come back to.
              </p>
              <div
                id="start-here"
                class="mt-6 flex scroll-mt-20 flex-wrap items-center gap-x-5 gap-y-1"
              >
                <.link
                  id={
                    if(@current_user, do: "home-hero-start-grid-link", else: "home-hero-sign-up-link")
                  }
                  href={
                    if @current_user,
                      do: ~p"/my/learning?new=true",
                      else: ~p"/users/register?#{%{return_to: ~p"/my/learning?new=true"}}"
                  }
                  data-preserve-auth-return="false"
                  data-analytics-event={
                    if @current_user, do: "start_grid_clicked", else: "sign_up_cta_clicked"
                  }
                  data-analytics-location="home_hero"
                  class="inline-flex min-h-12 items-center gap-2 rounded-md bg-teal-300 px-4 py-2.5 font-semibold text-slate-950 hover:bg-teal-200 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-200"
                >
                  {if @current_user, do: "Create a grid", else: "Create a free account"}
                  <.icon name="hero-arrow-right" class="h-4 w-4" />
                </.link>
                <.link
                  id="home-explore-link"
                  navigate={~p"/community"}
                  data-analytics-event="community_clicked"
                  data-analytics-location="home_hero"
                  class="inline-flex min-h-11 items-center gap-1.5 rounded text-sm font-semibold text-teal-200 underline decoration-teal-200/50 underline-offset-4 hover:text-white focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-200"
                >
                  Explore Community <.icon name="hero-arrow-right" class="h-3.5 w-3.5" />
                </.link>
              </div>
            </div>

            <div
              id="home-example-video"
              class="relative mx-auto aspect-video w-full max-w-[32rem] overflow-hidden rounded-xl border border-slate-700 bg-slate-900"
              phx-hook="YouTubeFacade"
              phx-update="ignore"
              data-video-id="nZOqbspGPfY"
              data-video-title="RationalGrid product video"
            >
              <img
                src={~p"/images/rationalgrid-video-preview-768.webp"}
                srcset={"#{~p"/images/rationalgrid-video-preview-768.webp"} 768w, #{~p"/images/rationalgrid-video-preview.webp"} 1280w"}
                sizes="(min-width: 1152px) 480px, (min-width: 768px) 45vw, 100vw"
                alt=""
                width="768"
                height="432"
                class="h-full w-full object-cover"
                decoding="async"
              />
              <button
                id="home-example-video-play"
                type="button"
                class="absolute inset-0 flex items-center justify-center bg-slate-950/30 text-white transition hover:bg-slate-950/45 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-teal-300"
                aria-label="Play RationalGrid product video"
              >
                <span class="flex size-16 items-center justify-center rounded-full bg-teal-300 text-slate-950 shadow-xl">
                  <.icon name="hero-play-solid" class="ml-1 size-8" />
                </span>
              </button>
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
              <p
                id="home-exploration-tools"
                class="mt-4 max-w-prose text-pretty text-base leading-7 text-slate-700"
              >
                The first answer gets you started. Pick a word to find out exactly what it means. Ask for evidence, try a what-if or compare different points of view.
              </p>
              <p class="mt-3 max-w-prose text-pretty text-base leading-7 text-slate-700">
                Each discovery becomes a branch in your grid. Follow a related idea or bring two branches together when you spot a connection.
              </p>
            </div>
            <div class="md:col-start-2 md:row-span-2 md:row-start-1 md:self-center">
              <LearningPreview.grid />
            </div>
            <div class="md:self-start">
              <div class="mt-3 flex flex-wrap items-center gap-x-4">
                <.link
                  id="home-example-grid-link"
                  href="https://rationalgrid.ai/g/does-ai-make-us-better-thinkers-9bbf4e"
                  data-analytics-event="case_study_clicked"
                  data-analytics-location="home_grid_story"
                  class="inline-flex min-h-11 items-center gap-2 rounded text-sm font-semibold text-teal-900 underline decoration-teal-800/50 underline-offset-4 hover:text-teal-950 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-800"
                >
                  Read Maya Darmon’s grid <.icon name="hero-arrow-right" class="h-4 w-4" />
                </.link>
                <.link
                  id="home-thinking-tools-link"
                  href={~p"/features/thinking-tools"}
                  class="inline-flex min-h-11 items-center rounded text-sm font-semibold text-teal-900 underline decoration-teal-800/50 underline-offset-4 hover:text-teal-950 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-800"
                >
                  Explore the thinking tools
                </.link>
              </div>
              <details id="home-more-examples" class="text-sm text-slate-700">
                <summary class="min-h-11 w-fit cursor-pointer rounded py-3 font-medium hover:text-teal-950 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-800">
                  More example grids
                </summary>
                <ul class="mt-1 flex flex-wrap gap-x-5 gap-y-1">
                  <li>
                    <.link
                      id="home-example-borges-link"
                      href="https://rationalgrid.ai/g/borges-and-infinity-9d9c28"
                      class="inline-flex min-h-11 items-center text-teal-900 underline underline-offset-4 hover:text-teal-950"
                    >Borges and infinity</.link>
                  </li>
                  <li>
                    <.link
                      id="home-example-experts-link"
                      href="https://rationalgrid.ai/g/how-can-you-trust-experts-without-surrendering-you-2aa336"
                      class="inline-flex min-h-11 items-center text-teal-900 underline underline-offset-4 hover:text-teal-950"
                    >When should you trust experts?</.link>
                  </li>
                </ul>
              </details>
            </div>
          </div>
        </section>

        <section
          id="home-learning-story"
          class="border-t border-indigo-100 bg-[#eeeffa]"
          aria-labelledby="home-learning-title"
        >
          <div class="mx-auto grid w-full max-w-6xl items-center gap-7 px-5 py-10 sm:px-8 sm:py-14 md:grid-cols-2 lg:gap-16">
            <div>
              <h2
                id="home-learning-title"
                class="text-balance font-serif text-3xl font-semibold leading-tight tracking-tight sm:text-5xl"
              >
                Remember and share
              </h2>
              <div class="mt-5 space-y-4">
                <div class="flex items-start gap-3">
                  <span class="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-amber-100 text-amber-950">
                    <.icon name="hero-bookmark" class="size-4" />
                  </span>
                  <div>
                    <h3 class="font-semibold leading-6">See what stuck</h3>
                    <p
                      id="home-recall"
                      class="mt-1 max-w-prose text-pretty text-sm leading-6 text-slate-700"
                    >
                      Organise grids, bookmarks and highlights in My Learning. A few days later, explain an idea from memory, then reopen your grid to see what you missed.
                    </p>
                  </div>
                </div>
                <div class="flex items-start gap-3">
                  <span class="inline-flex size-9 shrink-0 items-center justify-center rounded-lg bg-violet-200 text-violet-950">
                    <.icon name="hero-share" class="size-4" />
                  </span>
                  <div>
                    <h3 class="font-semibold leading-6">Share what you found</h3>
                    <p
                      id="home-share"
                      class="mt-1 max-w-prose text-pretty text-sm leading-6 text-slate-700"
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
                  class="inline-flex min-h-11 items-center gap-2 rounded text-sm font-semibold text-teal-900 underline decoration-teal-800/50 underline-offset-4 hover:text-teal-950 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-800"
                >
                  Open My Learning <.icon name="hero-arrow-right" class="h-4 w-4" />
                </.link>
                <.link
                  id="home-community-grids-link"
                  navigate={~p"/community"}
                  data-analytics-event="community_clicked"
                  data-analytics-location="home_community"
                  class="inline-flex min-h-11 items-center rounded text-sm font-semibold text-teal-900 underline decoration-teal-800/50 underline-offset-4 hover:text-teal-950 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-800"
                >
                  Explore community grids
                </.link>
              </div>
            </div>

            <LearningPreview.library />
          </div>
        </section>

        <footer id="home-footer" class="border-t border-slate-800 bg-slate-950 text-slate-200">
          <div class="mx-auto flex w-full max-w-6xl flex-wrap items-center justify-between gap-x-5 gap-y-1 px-5 py-3 sm:px-8">
            <p class="text-sm text-slate-300">Free and not-for-profit.</p>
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
                class="inline-flex h-11 w-11 items-center justify-center rounded-md hover:bg-slate-800 hover:text-white focus-visible:outline-2 focus-visible:outline-teal-200"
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
