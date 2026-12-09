defmodule DialecticWeb.HomeLive do
  use DialecticWeb, :live_view

  alias DialecticWeb.LearningPreview

  @description "Explore a question in a grid of connected ideas. Organise your grids, bookmarks and highlights in My Learning so you can revisit what you learned."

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
        <section id="home-hero" class="bg-slate-950 text-white" aria-labelledby="home-hero-title">
          <div class="mx-auto grid w-full max-w-6xl items-center gap-10 px-5 py-10 sm:px-8 sm:py-14 lg:grid-cols-[1fr_1fr] lg:gap-16 lg:py-16">
            <div>
              <p class="flex items-center gap-2.5 text-lg font-semibold text-slate-100">
                <img
                  id="home-hero-logo"
                  src={~p"/images/brandmark.svg"}
                  alt=""
                  width="32"
                  height="32"
                />
                <span id="home-hero-brand">RationalGrid</span>
              </p>
              <h1
                id="home-hero-title"
                class="mt-5 text-[clamp(2.125rem,6vw,3.75rem)] font-semibold leading-[1.08] tracking-tight text-white"
              >
                <span class="block">Learn today.</span>
                <span class="block text-teal-200">Remember tomorrow.</span>
              </h1>
              <p id="home-hero-subheading" class="mt-5 max-w-md text-lg leading-7 text-slate-300">
                Turn a question into a grid of connected ideas. Save what matters in My Learning so you can find it and build on it later.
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
                  id="home-community-grids-link"
                  navigate={~p"/community"}
                  data-analytics-event="community_clicked"
                  data-analytics-location="home_community"
                  class="inline-flex min-h-11 items-center rounded text-sm font-semibold text-teal-200 underline decoration-teal-200/50 underline-offset-4 hover:text-white focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-200"
                >
                  Explore community grids
                </.link>
              </div>
            </div>

            <div id="home-grid-story" class="min-w-0">
              <h2 class="text-lg font-semibold text-white">Follow the question in a grid</h2>
              <p class="mt-1.5 max-w-prose text-sm leading-6 text-slate-300">
                Ask a follow-up, check a source or add your own thought. Each branch stays connected to the idea it came from.
              </p>
              <LearningPreview.grid />
              <.link
                id="home-example-grid-link"
                href="https://rationalgrid.ai/g/does-ai-make-us-better-thinkers-9bbf4e"
                data-analytics-event="case_study_clicked"
                data-analytics-location="home_grid_story"
                class="mt-2 inline-flex min-h-11 items-center gap-2 rounded text-sm font-semibold text-teal-200 underline decoration-teal-200/50 underline-offset-4 hover:text-white focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-200"
              >
                Read Maya Darmon’s grid <.icon name="hero-arrow-right" class="h-4 w-4" />
              </.link>
              <details id="home-more-examples" class="text-sm text-slate-300">
                <summary class="w-fit cursor-pointer rounded py-2 font-medium hover:text-white focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-200">
                  More example grids
                </summary>
                <ul class="mt-1 flex flex-wrap gap-x-5 gap-y-1">
                  <li>
                    <.link
                      id="home-example-borges-link"
                      href="https://rationalgrid.ai/g/borges-and-infinity-9d9c28"
                      class="inline-flex min-h-11 items-center text-teal-200 underline underline-offset-4 hover:text-white"
                    >Borges and infinity</.link>
                  </li>
                  <li>
                    <.link
                      id="home-example-experts-link"
                      href="https://rationalgrid.ai/g/how-can-you-trust-experts-without-surrendering-you-2aa336"
                      class="inline-flex min-h-11 items-center text-teal-200 underline underline-offset-4 hover:text-white"
                    >When should you trust experts?</.link>
                  </li>
                </ul>
              </details>
            </div>
          </div>
        </section>

        <section id="home-learning-story" aria-labelledby="home-learning-title">
          <div class="mx-auto grid w-full max-w-6xl items-center gap-7 px-5 py-10 sm:px-8 sm:py-14 lg:grid-cols-[1fr_1fr] lg:gap-16">
            <div>
              <h2
                id="home-learning-title"
                class="max-w-md font-serif text-3xl font-semibold leading-tight tracking-tight sm:text-4xl"
              >
                Come back to what you learned
              </h2>
              <p class="mt-4 max-w-prose text-base leading-7 text-slate-700">
                Group your grids by topic or organise them into collections and folders in My Learning. Bookmark an idea or highlight a passage to return to it in context.
              </p>
              <p id="home-recall" class="mt-3 max-w-prose text-base leading-7 text-slate-700">
                A few days later, explain from memory when AI helps you think and when it replaces practice. Reopen what you saved to check what you missed, then add your own example to the grid.
              </p>
              <.link
                :if={@current_user}
                id="home-my-learning-link"
                href={~p"/my/learning"}
                class="mt-2 inline-flex min-h-11 items-center gap-2 rounded text-sm font-semibold text-teal-800 underline decoration-teal-800/50 underline-offset-4 hover:text-teal-950 focus-visible:outline-2 focus-visible:outline-offset-4 focus-visible:outline-teal-800"
              >
                Open My Learning <.icon name="hero-arrow-right" class="h-4 w-4" />
              </.link>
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
                href={~p"/intro/ai"}
                class="inline-flex min-h-11 items-center hover:underline"
              >AI &amp; data use</.link>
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
