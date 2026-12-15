defmodule DialecticWeb.NodeComp do
  use DialecticWeb, :live_component

  alias Dialectic.Responses.GuidedLearningPlan
  alias DialecticWeb.GraphHelpers
  alias DialecticWeb.GridJourney
  alias DialecticWeb.Utils.NodeTitleHelper

  @impl true
  def update(assigns, socket) do
    base_node =
      case Map.get(assigns, :node) do
        %{} = n -> n
        _ -> %{}
      end

    # Normalize required fields so template can use @node.id/content/children/parents directly
    node =
      base_node
      |> Map.put_new(:id, "")
      |> Map.put_new(:content, "")
      |> Map.put_new(:class, "")
      |> Map.put_new(:children, [])
      |> Map.put_new(:parents, [])

    node_id = Map.get(node, :id, "")
    guided_actions = guided_options(assigns, :guided_actions, node, &GuidedLearningPlan.actions/1)
    guided_paths = guided_options(assigns, :guided_paths, node, &GuidedLearningPlan.paths/1)

    {:ok,
     assign(socket,
       node_id: node_id,
       search_highlight: Map.get(assigns, :search_highlight),
       node: node,
       user: Map.get(assigns, :user),
       form: Map.get(assigns, :form),
       cut_off: Map.get(assigns, :cut_off, 500),
       ask_question: Map.get(assigns, :ask_question, true),
       focus_reply?: Map.get(assigns, :focus_reply?, false),
       prompt_mode: Map.get(assigns, :prompt_mode, "university"),
       graph_id: Map.get(assigns, :graph_id, ""),
       graph_struct: Map.get(assigns, :graph_struct),
       graph_owner_id: Map.get(assigns, :graph_owner_id),
       current_user: Map.get(assigns, :current_user),
       can_edit: Map.get(assigns, :can_edit, false),
       node_highlights: Map.get(assigns, :node_highlights, []),
       node_highlights_open:
         node_id == Map.get(socket.assigns, :node_id) &&
           Map.get(socket.assigns, :node_highlights_open, false),
       menu_visible: Map.get(assigns, :menu_visible, true),
       streaming: Map.get(assigns, :streaming, false),
       guided_actions: guided_actions,
       guided_paths: guided_paths,
       guided_path_form: Map.get(assigns, :guided_path_form, to_form(%{}, as: :guided_paths)),
       max_explore_items: Map.get(assigns, :max_explore_items, 3),
       presentation_mode: Map.get(assigns, :presentation_mode, :off),
       token: Map.get(assigns, :token)
     )}
  end

  @impl true
  def handle_event("toggle_node_highlights", _params, socket) do
    {:noreply, assign(socket, :node_highlights_open, !socket.assigns.node_highlights_open)}
  end

  @regeneratable_classes [
    "thesis",
    "antithesis",
    "ideas",
    "answer",
    "learning_plan",
    "explain",
    "synthesis",
    "clarify",
    "assumptions",
    "counterexample",
    "implications",
    "blind_spots",
    "says_who",
    "who_disagrees",
    "steel_man",
    "what_if"
  ]

  defp show_regenerate_cta?(%{id: id, class: class}) when is_binary(id) and is_binary(class) do
    id != "" and id != "start" and class in @regeneratable_classes
  end

  defp show_regenerate_cta?(_node), do: false

  defp guided_options(assigns, key, node, fallback) do
    case Map.get(assigns, key, []) do
      [] ->
        case GuidedLearningPlan.normalize(Map.get(node, :guided_plan)) do
          {:ok, plan} ->
            plan
            |> fallback.()
            |> Enum.map(&Map.put_new(&1, :disabled, false))

          {:error, _errors} ->
            []
        end

      options ->
        options
    end
  end

  defp interactive_learning_plan?(%{class: "learning_plan"} = node) do
    match?({:ok, _plan}, GuidedLearningPlan.normalize(Map.get(node, :guided_plan)))
  end

  defp interactive_learning_plan?(_node), do: false

  defp learning_plan(assigns) do
    ~H"""
    <div id={"guided-learning-plan-#{@node.id}"} class="not-prose space-y-7 pb-3 pt-1">
      <section id="guided-plan-actions">
        <div class="flex items-end justify-between gap-4">
          <div>
            <h3 class="font-serif text-lg font-semibold leading-6 text-base-content">
              Best next actions
            </h3>
            <p class="mt-0.5 text-xs leading-5 text-muted-content">
              Choose one to continue immediately.
            </p>
          </div>
          <span class="hidden text-[10px] font-semibold uppercase tracking-[0.14em] text-muted-content sm:block">
            One action
          </span>
        </div>

        <div class="mt-3 grid gap-3">
          <%= for {recommendation, index} <- Enum.with_index(@guided_actions) do %>
            <% action_disabled = recommendation.disabled || !@can_edit %>
            <button
              id={"guided-plan-action-#{index}"}
              type="button"
              phx-click="apply_guided_next_action"
              phx-value-action={recommendation.action}
              phx-value-id={@node.id}
              disabled={action_disabled}
              aria-disabled={to_string(action_disabled)}
              aria-describedby={"guided-plan-action-tooltip-#{index}"}
              class={[
                "daisy-btn daisy-btn-ghost h-auto whitespace-normal",
                "group flex w-full flex-col rounded-2xl border p-4 text-left shadow-sm transition duration-200 focus-visible:outline-hidden focus-visible:ring-2 focus-visible:ring-accent focus-visible:ring-offset-2",
                action_disabled && "cursor-not-allowed border-line bg-base-300/80",
                !action_disabled && recommendation.recommended &&
                  "border-accent/35 bg-gradient-to-br from-accent/12 via-base-100 to-base-100 ring-1 ring-accent hover:border-accent/35 hover:shadow-md",
                !action_disabled && !recommendation.recommended &&
                  "border-line bg-base-100 hover:border-line hover:shadow-md"
              ]}
            >
              <span class="flex w-full items-start justify-between gap-2">
                <span class="flex min-w-0 items-start gap-2.5">
                  <span class="group/tool relative shrink-0">
                    <span
                      data-guided-action-icon={recommendation.action}
                      class={[
                        "inline-flex h-8 w-8 items-center justify-center rounded-lg shadow-sm ring-1 ring-inset ring-line/5",
                        DialecticWeb.ColUtils.advanced_tool_icon_class(recommendation.action)
                      ]}
                    >
                      <.icon name={recommendation.icon} class="h-4 w-4" />
                    </span>
                    <span id={"guided-plan-action-tooltip-#{index}"} role="tooltip" class="sr-only">
                      {recommendation.tool_description}
                    </span>
                    <span
                      aria-hidden="true"
                      class="pointer-events-none invisible absolute bottom-full left-0 z-30 mb-2 w-52 rounded-lg bg-neutral px-3 py-2 text-xs font-medium leading-4 text-base-content opacity-0 shadow-xl transition-opacity group-hover/tool:visible group-hover/tool:opacity-100"
                    >
                      {recommendation.tool_description}
                    </span>
                  </span>
                  <span class={[
                    "min-w-0 pt-1 text-sm font-semibold leading-5",
                    if(action_disabled, do: "text-muted-content", else: "text-base-content")
                  ]}>
                    {recommendation.label}
                  </span>
                </span>
                <span
                  :if={recommendation.recommended}
                  class="daisy-badge daisy-badge-sm h-auto shrink-0 rounded-full bg-accent px-2 py-0.5 text-[9px] font-bold uppercase tracking-wide text-accent-content"
                >
                  Recommended
                </span>
                <span
                  :if={recommendation.disabled}
                  class="daisy-badge daisy-badge-sm h-auto shrink-0 rounded-full bg-base-300 px-2 py-0.5 text-[9px] font-bold uppercase tracking-wide text-muted-content"
                >
                  Already asked
                </span>
              </span>
              <span class={[
                "mt-2 block text-sm leading-5",
                if(action_disabled, do: "text-muted-content", else: "text-muted-content")
              ]}>
                {recommendation.reason}
              </span>
              <span
                :if={Map.get(recommendation, :target)}
                id={"guided-plan-action-target-#{index}"}
                class="mt-2 block text-xs leading-5 text-muted-content"
              >
                Applies to: {recommendation.target.title}
              </span>
              <span
                :if={!action_disabled}
                class="mt-3 inline-flex items-center gap-1.5 text-xs font-semibold text-accent"
              >
                Continue <.icon name="hero-arrow-right" class="h-3.5 w-3.5" />
              </span>
            </button>
          <% end %>
        </div>
      </section>

      <section :if={@guided_paths != []} id="guided-plan-paths" class="border-t border-line pt-6">
        <div>
          <h3 class="font-serif text-lg font-semibold leading-6 text-base-content">
            Paths to explore
          </h3>
          <p class="mt-0.5 text-xs leading-5 text-muted-content">
            Select up to {@max_explore_items}. Each path creates one AI request.
          </p>
        </div>

        <.form
          for={@guided_path_form}
          id="guided-plan-path-form"
          phx-submit="submit_guided_paths"
          class="mt-3 space-y-3"
        >
          <%= for path <- @guided_paths do %>
            <% path_disabled = path.disabled || !@can_edit %>
            <div
              id={"guided-plan-path-#{path.id}"}
              class={[
                "rounded-2xl border p-4 shadow-sm transition",
                if(path_disabled,
                  do: "border-line bg-base-300/80",
                  else:
                    "border-line bg-base-100 hover:border-accent/35 has-[:checked]:border-accent/35 has-[:checked]:bg-accent/8 has-[:checked]:ring-1 has-[:checked]:ring-accent"
                )
              ]}
            >
              <div class="flex items-start justify-between gap-3">
                <.input
                  type="checkbox"
                  id={"guided-plan-path-checkbox-#{path.id}"}
                  name={"paths[#{path.id}]"}
                  value="false"
                  label={path.label}
                  disabled={path_disabled}
                />
                <span
                  :if={path.disabled}
                  class="daisy-badge daisy-badge-sm h-auto shrink-0 rounded-full bg-base-300 px-2 py-0.5 text-[10px] font-bold uppercase tracking-wide text-muted-content"
                >
                  Already explored
                </span>
              </div>
              <p class={[
                "mt-3 font-serif text-base font-semibold leading-5",
                if(path_disabled, do: "text-muted-content", else: "text-base-content")
              ]}>
                {path.question}
              </p>
              <p class={[
                "mt-1.5 text-xs leading-5",
                if(path_disabled, do: "text-muted-content", else: "text-muted-content")
              ]}>
                {path.reason}
              </p>
            </div>
          <% end %>

          <button
            id="guided-plan-path-submit"
            type="submit"
            disabled={!@can_edit || Enum.all?(@guided_paths, & &1.disabled)}
            class="daisy-btn daisy-btn-neutral h-auto inline-flex w-full items-center justify-center gap-2 rounded-xl px-4 py-2.5 text-sm font-semibold shadow-sm transition focus-visible:outline-hidden focus-visible:ring-2 focus-visible:ring-strong-line focus-visible:ring-offset-2 disabled:cursor-not-allowed disabled:opacity-50"
          >
            Explore selected paths <.icon name="hero-arrow-right" class="h-4 w-4" />
          </button>
        </.form>
      </section>
    </div>
    """
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div
      id={"node-search-content-#{@node.id}"}
      phx-hook="SearchHighlights"
      data-search-node-id={@search_highlight && @search_highlight.node_id}
      data-search-target-id={"node-content-#{@node.id}"}
      data-search-terms={Jason.encode!(if(@search_highlight, do: @search_highlight.terms, else: []))}
      class="h-full min-h-0"
    >
      <div
        id={"node-menu-" <> @node_id}
        class="relative flex h-full min-h-0 flex-col"
        phx-hook={unless GraphHelpers.origin_branching_disabled?(@node), do: "TextSelectionHook"}
        data-node-id={@node.id}
        data-mudg-id={@graph_id}
        data-streaming={to_string(@streaming)}
        style="height: 100%; padding-bottom: env(safe-area-inset-bottom);"
      >
        <%= if @node.id == "start" do %>
          <.live_component module={DialecticWeb.StartTutorialComp} id="start-tutorial" />
        <% else %>
          <%!-- Thread View (Ancestor Chain) — hidden for now, revisit when full breadcrumb is implemented --%>

          <div
            class={[
              "min-h-0 flex-1 overflow-y-auto scroll-smooth px-3 pb-12 pt-3 sm:px-5 lg:px-6",
              String.length(@node.content) == 0 && "hidden"
            ]}
            id={"tt-node-" <> @node.id}
          >
            <div
              class="summary-content modal-responsive mx-auto w-full max-w-3xl"
              id={"tt-summary-content-" <> @node.id}
            >
              <div id={"node-content-#{@node.id}"}>
                <div id={"node-content-inner-#{@node.id}"}>
                  <div
                    :if={@search_highlight && @search_highlight.node_id == @node.id}
                    id="graph-search-match-notice"
                    role="status"
                    class="mb-4 flex flex-wrap items-center justify-between gap-2 rounded-lg border border-warning/35 bg-warning/12 px-3 py-2 text-sm text-warning"
                  >
                    <span>Search matches: “{@search_highlight.query}”</span>
                    <button
                      id="graph-clear-search-matches"
                      type="button"
                      phx-click="clear_search_highlight"
                      class="daisy-btn daisy-btn-link h-auto min-h-11 rounded-md px-2 font-semibold underline underline-offset-2 focus-visible:outline-2 focus-visible:outline-warning"
                    >
                      Clear
                    </button>
                  </div>
                  <% starting_question? = GraphHelpers.origin_node?(@node) %>
                  <% question? = @node.class == "question" && !starting_question? %>
                  <GridJourney.parents :if={!starting_question?} node={@node} />
                  <header
                    id={"node-title-header-#{@node.id}"}
                    class={[
                      "relative",
                      case {starting_question?, question?} do
                        {true, _} ->
                          "mb-5 rounded-xl border border-primary/35 border-l-4 border-l-primary bg-primary/12 px-4 py-4 sm:px-5"

                        {_, true} ->
                          "mb-3 rounded-e-field border-s-2 border-s-info/60 bg-info/7 px-3 py-3 sm:px-4"

                        _ ->
                          "mb-5 border-b border-line pb-5"
                      end
                    ]}
                  >
                    <% noted? = @user in (Map.get(@node, :noted_by) || []) %>
                    <% bookmark_description =
                      cond do
                        !@current_user -> "Log in to bookmark"
                        noted? -> "Remove bookmark"
                        true -> "Bookmark this node"
                      end %>
                    <div class={[
                      "flex flex-wrap items-center gap-x-2 gap-y-1",
                      if(starting_question?, do: "mb-3", else: "mb-2")
                    ]}>
                      <p
                        id={"node-title-type-#{@node.id}"}
                        class={[
                          "text-xs font-semibold",
                          starting_question? && "inline-flex items-center gap-2 text-primary",
                          !starting_question? &&
                            "daisy-badge daisy-badge-sm h-auto rounded-full px-2.5 py-1",
                          !starting_question? && DialecticWeb.ColUtils.badge_class(@node.class)
                        ]}
                      >
                        <%= cond do %>
                          <% starting_question? -> %>
                            <img
                              src={~p"/images/favicon-32.png"}
                              alt=""
                              width="20"
                              height="20"
                            /> Starting question
                          <% ThinkingTools.key(@node.class) -> %>
                            <.tool_link tool={@node.class} new_tab>{DialecticWeb.ColUtils.node_type_label(
                              @node.class
                            )}</.tool_link>
                          <% true -> %>
                            {DialecticWeb.ColUtils.node_type_label(@node.class)}
                        <% end %>
                      </p>
                      <DialecticWeb.NodeReadingTools.node_actions
                        :if={!starting_question? && !question?}
                        prefix="graph"
                        node_id={@node.id}
                        bookmarked?={noted?}
                        bookmark_description={bookmark_description}
                        highlight_count={length(@node_highlights)}
                        open?={@node_highlights_open}
                        toggle_target={@myself}
                        shortcut
                      />
                    </div>
                    <%= if starting_question? || question? do %>
                      <DialecticWeb.NodeReadingTools.question_prompt
                        id={"markdown-title-#{@node.id}"}
                        title={
                          NodeTitleHelper.extract_node_title(
                            %{@node | content: String.trim_leading(@node.content || "")},
                            max_length: :infinity
                          )
                        }
                        prominent?={
                          starting_question? && !GraphHelpers.origin_branching_disabled?(@node)
                        }
                      />
                    <% else %>
                      <div class="min-w-0">
                        <h2 class="reader-heading reader-title break-words font-semibold leading-[1.15] tracking-tight text-base-content">
                          <span
                            phx-hook="Markdown"
                            id={"markdown-title-#{@node.id}"}
                            data-md={@node.content || ""}
                            data-title-only="true"
                          ></span>
                        </h2>
                      </div>
                    <% end %>
                    <DialecticWeb.NodeReadingTools.source_passage
                      node={@node}
                      graph_id={@graph_id}
                      prefix="grid"
                    />
                    <button
                      :if={@can_edit && !question? && !starting_question?}
                      type="button"
                      id={"grid-ask-#{@node.id}"}
                      phx-click={JS.focus(to: "#global-chat-input")}
                      class="daisy-btn daisy-btn-ghost node-menu-action h-auto rounded-lg font-medium text-muted-content hover:text-primary focus-visible:text-primary"
                    >
                      <.icon name="hero-chat-bubble-left-right" class="size-3.5" />
                      Ask about this answer
                    </button>
                    <DialecticWeb.NodeReadingTools.node_highlights
                      :if={!starting_question? && !question?}
                      prefix="graph"
                      node_id={@node.id}
                      graph_id={@graph_id}
                      highlights={@node_highlights}
                      open?={@node_highlights_open}
                    />
                  </header>
                  <article
                    class="reader-prose prose max-w-none w-full prose-headings:tracking-tight prose-a:break-words"
                    data-role="node-content"
                  >
                    <%!-- Client-side Markdown rendering via Markdown hook --%>
                    <p
                      :if={starting_question? && graph_tags(@graph_struct) != []}
                      id={"origin-intro-subheading-#{@node.id}"}
                      class="not-prose mb-4 text-sm leading-6 text-muted-content"
                    >
                      <span class="font-semibold text-base-content">Topics</span>
                      {Enum.map_join(graph_tags(@graph_struct), ", ", &tag_label/1)}
                    </p>

                    <div
                      class={[
                        "w-full pb-2",
                        starting_question? && "px-1 sm:px-2"
                      ]}
                      data-children={length(@node.children)}
                      id={"list-detector-" <> @node.id}
                    >
                      <div
                        :if={!question? && !GraphHelpers.origin_branching_disabled?(@node)}
                        id={"branch-from-text-hint-#{@node.id}"}
                        phx-hook="DismissibleHint"
                        data-dismiss-key="rg:dismissed:branch-from-text:v1"
                        class="not-prose relative my-4 rounded-md border border-primary/35 bg-primary/12 px-3 py-2 pr-11"
                        hidden
                      >
                        <div class="flex items-center gap-2.5">
                          <p class="min-w-0 text-sm leading-5 text-primary">
                            Select a phrase to ask about it.
                          </p>
                        </div>
                        <button
                          id={"branch-from-text-hint-dismiss-#{@node.id}"}
                          type="button"
                          data-dismiss-hint
                          class="daisy-btn daisy-btn-ghost daisy-btn-sm absolute right-2.5 top-2.5 inline-flex h-7 w-7 items-center justify-center rounded-full text-muted-content transition hover:bg-base-100/90 hover:text-base-content focus-visible:outline-hidden focus-visible:ring-2 focus-visible:ring-primary focus-visible:ring-offset-2"
                          aria-label="Dismiss selection tip"
                          title="Dismiss tip"
                        >
                          <.icon name="hero-x-mark" class="h-4 w-4" />
                        </button>
                      </div>

                      <DialecticWeb.SourceStatus.source_status
                        :if={!@streaming}
                        node={@node}
                        id={"node-source-status-#{@node.id}"}
                      />
                      <DialecticWeb.SourceStatus.action_targets
                        node={@node}
                        id={"node-action-targets-#{@node.id}"}
                      />
                      <%= if interactive_learning_plan?(@node) do %>
                        <%= if @current_user do %>
                          <.learning_plan
                            node={@node}
                            guided_actions={@guided_actions}
                            guided_paths={@guided_paths}
                            guided_path_form={@guided_path_form}
                            max_explore_items={@max_explore_items}
                            can_edit={@can_edit}
                          />
                        <% else %>
                          <div
                            id={"guided-learning-login-#{@node.id}"}
                            class="not-prose rounded-2xl border border-accent/35 bg-accent/8 p-4"
                          >
                            <p class="text-sm font-semibold text-accent">
                              Create an account to use this learning plan
                            </p>
                            <p class="mt-1 text-xs leading-5 text-accent">
                              Registration is free and unlocks recommended branches and parallel exploration paths.
                            </p>
                            <button
                              id={"guided-learning-login-button-#{@node.id}"}
                              type="button"
                              phx-click="show_login_required"
                              class="daisy-btn daisy-btn-accent h-auto mt-3 inline-flex items-center gap-1.5 rounded-full px-3.5 py-2 text-xs font-semibold shadow-sm transition focus-visible:outline-hidden focus-visible:ring-2 focus-visible:ring-accent focus-visible:ring-offset-2"
                            >
                              Create account or sign in
                              <.icon name="hero-arrow-right" class="h-3.5 w-3.5" />
                            </button>
                          </div>
                        <% end %>
                      <% else %>
                        <div
                          phx-hook="Markdown"
                          phx-update="ignore"
                          class="cursor-text selection:bg-warning/15 selection:text-base-content"
                          id={"markdown-body-#{@node.id}"}
                          data-md={@node.content || ""}
                          data-grounding={DialecticWeb.MarkdownGrounding.encode(@node)}
                          data-body-only="true"
                          data-follow-up-audience={
                            if(@graph_struct && @graph_struct.is_public, do: "public", else: "shared")
                          }
                          data-follow-up-node-id={@node.id}
                          data-enhance-follow-up-questions={to_string(@can_edit && !question?)}
                          data-existing-follow-up-questions={
                            GraphHelpers.existing_follow_up_questions_json(@node)
                          }
                        >
                        </div>
                      <% end %>
                    </div>
                  </article>

                  <%= if GraphHelpers.origin_branching_disabled?(@node) do %>
                    <% entry = GridJourney.entry(@graph_id, @node) %>
                    <% first_branch = entry.first %>
                    <div
                      id={"origin-intro-#{@node.id}"}
                      class="mt-3 border-t border-line pt-3"
                      data-external="true"
                      data-role="origin-intro"
                    >
                      <div class="flex flex-wrap items-center gap-x-4">
                        <button
                          :if={first_branch}
                          id="origin-first-response"
                          type="button"
                          phx-click={JS.push("node_clicked") |> JS.focus(to: "#side-drawer-scroll")}
                          phx-value-id={first_branch.id}
                          class="daisy-btn daisy-btn-primary h-auto inline-flex min-h-11 items-center gap-2 rounded-md px-3 text-sm font-semibold focus-visible:outline-2 focus-visible:outline-offset-2 focus-visible:outline-primary"
                        >
                          {if(first_branch.class == "answer",
                            do: "Open first answer",
                            else: "Open first branch"
                          )}
                          <.icon name="hero-arrow-right" class="h-4 w-4" />
                        </button>
                        <button
                          id="origin-quick-help"
                          type="button"
                          phx-click="open_help_modal"
                          class="daisy-btn daisy-btn-link h-auto min-h-11 text-sm font-semibold text-primary underline underline-offset-4 hover:text-primary"
                        >How it works</button>
                      </div>
                      <GridJourney.directions items={entry.directions} entry={entry} />
                      <DialecticWeb.WorkspaceBarComp.contribution_sign_in
                        :if={!@current_user}
                        id={"node-inquiry-actions-#{@node.id}-sign-in"}
                      />
                    </div>
                  <% else %>
                    <GridJourney.directions
                      items={GridJourney.children(@node)}
                      question={@node.class == "question"}
                    />
                    <.live_component
                      module={DialecticWeb.ActionToolbarComp}
                      public?={@graph_struct.is_public}
                      id={"action-toolbar-#{@node.id}"}
                      node={@node}
                      user={@user}
                      current_user={@current_user}
                      graph_id={@graph_id}
                      can_edit={@can_edit}
                      form={@form}
                      prompt_mode={@prompt_mode}
                      ask_question={@ask_question}
                      focus_reply?={@focus_reply?}
                    />
                  <% end %>
                </div>
              </div>
            </div>
          </div>

          <%= if String.length(@node.content) == 0 do %>
            <DialecticWeb.GenerationComponents.response_placeholder
              id={"generation-placeholder-#{@node.id}"}
              status_id={"generation-status-#{@node.id}"}
              response_level={Map.get(@node, :response_level)}
              class="node mb-2"
            >
              <div
                :if={@can_edit && show_regenerate_cta?(@node)}
                class="thinking-regenerate-cta flex flex-col gap-3 rounded-2xl border border-accent/35 bg-base-100/90 p-4 shadow-lg shadow-neutral/70 backdrop-blur sm:flex-row sm:items-center sm:justify-between"
              >
                <div class="min-w-0">
                  <p class="text-sm font-semibold text-base-content">Taking longer than expected?</p>
                  <p class="mt-0.5 text-sm text-muted-content">
                    You can safely replace this placeholder and try generating it again.
                  </p>
                </div>

                <button
                  id={"regenerate-thinking-node-#{@node.id}"}
                  type="button"
                  class="daisy-btn daisy-btn-accent h-auto inline-flex shrink-0 items-center justify-center gap-2 rounded-xl px-4 py-2.5 text-sm font-semibold shadow-lg shadow-neutral/80 transition hover:shadow-neutral/80 focus-visible:outline-hidden focus-visible:ring-4 focus-visible:ring-accent"
                  phx-click="node_regenerate"
                  phx-value-id={@node.id}
                  data-confirm="Try generating this node again? The stuck placeholder will be replaced."
                  title="Regenerate this stuck node"
                >
                  <.icon name="hero-arrow-path" class="h-4 w-4" />
                  <span>Regenerate</span>
                </button>
              </div>
            </DialecticWeb.GenerationComponents.response_placeholder>
          <% end %>
        <% end %>
      </div>
    </div>
    """
  end

  defp graph_tags(%{} = graph) do
    graph
    |> Map.get(:tags, [])
    |> case do
      tags when is_list(tags) ->
        tags
        |> Enum.filter(&(is_binary(&1) and String.trim(&1) != ""))
        |> Enum.take(4)

      _other ->
        []
    end
  end

  defp graph_tags(_graph), do: []
end
