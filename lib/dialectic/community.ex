defmodule Dialectic.Community do
  import Ecto.Query
  alias Dialectic.Accounts.{CuratedGrid, Graph, User}
  alias Dialectic.GridActivity.{Actions, Log}
  alias Dialectic.Repo

  defp published_graphs do
    from g in Graph,
      where: g.is_published and g.is_public and (g.is_deleted == false or is_nil(g.is_deleted))
  end

  def public_catalog do
    from g in published_graphs(), join: author in User, on: author.id == g.user_id
  end

  def home_questions do
    questions =
      from [g, author] in public_catalog(),
        where:
          not is_nil(g.slug) and g.slug != "" and like(g.title, "%?") and
            fragment("length(?) <= 110", g.title),
        windows: [
          creator: [partition_by: g.user_id, order_by: [desc: g.inserted_at, asc: g.title]]
        ],
        select: %{
          slug: g.slug,
          title: g.title,
          username: author.username,
          started: g.inserted_at,
          rank: over(row_number(), :creator)
        }

    Repo.all(
      from q in subquery(questions),
        order_by: [asc: q.rank, desc: q.started, asc: q.title],
        limit: 3,
        select: %{slug: q.slug, title: q.title, username: q.username}
    )
  end

  def summaries do
    from g in published_graphs(),
      left_join: author in User,
      on: author.id == g.user_id,
      left_join: pick in CuratedGrid,
      on: pick.graph_title == g.title and pick.section == "curated",
      inner_lateral_join:
        stats in fragment(
          """
          SELECT count(*) AS total,
            count(*) FILTER (WHERE n->>'class'='question') AS questions,
            count(*) FILTER (WHERE n->>'class'='user') AS thoughts,
            bool_or(n->>'class'='question' AND length(n->>'content') BETWEEN 35 AND 175
              AND right(btrim(n->>'content'),1)=chr(63) AND n->>'content' NOT ILIKE 'please explain:%') AS has_prompt,
            bool_or(n->>'class' IN ('question','user') AND n->>'user' NOT IN ('','anonymous',?)) AS shared,
            array_agg(n->>'id') AS visible_ids
          FROM jsonb_array_elements(CASE WHEN jsonb_typeof(?->'nodes')='array' THEN ?->'nodes' ELSE '[]'::jsonb END) AS n
          WHERE n->>'compound' IS DISTINCT FROM 'true' AND n->>'deleted' IS DISTINCT FROM 'true'
          """,
          author.email,
          g.data,
          g.data
        ),
      on: true,
      as: :stats,
      select: %{
        title: g.title,
        slug: g.slug,
        tags: g.tags,
        inserted_at: g.inserted_at,
        updated_at: g.updated_at,
        locked: g.is_locked,
        author_id: author.id,
        author_name: author.username,
        author_avatar_url: author.avatar_path,
        curated: not is_nil(pick.id),
        node_count: type(stats.total, :integer),
        questions: type(stats.questions, :integer),
        thoughts: type(stats.thoughts, :integer),
        shared: coalesce(type(stats.shared, :boolean), false),
        has_prompt: coalesce(type(stats.has_prompt, :boolean), false)
      }
  end

  def with_activity(query) do
    actions = [
      Actions.node_comment_created(),
      Actions.node_follow_up_created(),
      Actions.node_selection_question_created()
    ]

    latest =
      from event in Log,
        where: event.graph_title == parent_as(:grid).title and event.action in ^actions,
        where: fragment("? = ANY(?)", event.node_id, parent_as(:stats).visible_ids),
        order_by: [desc: event.inserted_at, desc: event.id],
        limit: 1,
        select: %{at: event.inserted_at, action: event.action, node_id: event.node_id}

    from g in query,
      as: :grid,
      left_lateral_join: last in subquery(latest),
      on: true,
      select_merge: %{
        activity_at: last.at,
        activity_action: last.action,
        activity_id: last.node_id
      }
  end

  def discover(query) do
    ranked =
      from g in query,
        windows: [
          creator: [
            partition_by: g.author_id,
            order_by: [
              desc: g.has_prompt,
              desc: g.thoughts > 0,
              desc: g.questions >= 3,
              desc: not is_nil(g.activity_at),
              desc: g.shared,
              desc: g.curated,
              desc: g.inserted_at,
              asc: g.title
            ]
          ],
          topic: [
            partition_by: fragment("lower(?[1])", g.tags),
            order_by: [
              desc: g.has_prompt,
              desc: g.shared,
              desc: g.curated,
              desc: g.inserted_at,
              asc: g.title
            ]
          ]
        ],
        select_merge: %{
          creator_rank: over(row_number(), :creator),
          topic_rank: over(row_number(), :topic)
        }

    from g in subquery(ranked),
      order_by: [
        asc: g.creator_rank,
        desc: g.has_prompt,
        desc: g.shared,
        asc: g.topic_rank,
        desc: g.thoughts > 0,
        desc: g.curated,
        desc: coalesce(g.activity_at, g.inserted_at),
        asc: g.title
      ]
  end

  def surprise do
    from(g in subquery(summaries()),
      where:
        not is_nil(g.author_id) and not is_nil(g.slug) and g.node_count >= 4 and
          (g.questions > 0 or g.thoughts > 0),
      order_by: fragment("random()"),
      limit: 1,
      select: %{slug: g.slug}
    )
    |> Repo.one()
  end

  def enrich([], _), do: []

  def enrich(entries, category) do
    titles = Enum.map(entries, & &1.graph.title)

    contributions =
      from(g in Graph,
        where:
          g.title in ^titles and g.is_public and g.is_published and
            (g.is_deleted == false or is_nil(g.is_deleted)),
        inner_lateral_join:
          n in fragment(
            """
              SELECT node->>'id' AS id, node->>'class' AS kind, node->>'user' AS identity,
                     left(node->>'content', 600) AS body
              FROM jsonb_array_elements(CASE WHEN jsonb_typeof(?->'nodes')='array' THEN ?->'nodes' ELSE '[]'::jsonb END) AS node
              WHERE node->>'compound' IS DISTINCT FROM 'true' AND node->>'deleted' IS DISTINCT FROM 'true'
                AND node->>'class' IN ('question','user','answer','thesis','antithesis','synthesis','explain') AND node->>'id' <> ''
                AND btrim(node->>'content') <> ''
            """,
            g.data,
            g.data
          ),
        on: true,
        left_join: u in User,
        on: u.email == n.identity and n.kind in ["question", "user"],
        select: %{
          title: g.title,
          id: n.id,
          kind: n.kind,
          body: n.body,
          user_id: u.id,
          username: u.username,
          avatar: u.avatar_path
        }
      )
      |> Repo.all()
      |> Enum.group_by(& &1.title)

    Enum.map(entries, fn entry ->
      graph = entry.graph
      nodes = Map.get(contributions, graph.title, [])

      people =
        nodes
        |> Enum.filter(
          &(&1.user_id && &1.user_id != graph.author_id && &1.username not in [nil, ""])
        )
        |> Enum.uniq_by(& &1.user_id)
        |> Enum.sort_by(& &1.username)

      preview =
        nodes
        |> Enum.map(&Map.put(&1, :text, excerpt(&1.body)))
        |> Enum.reject(
          &(&1.text == "" || String.downcase(&1.text) == String.downcase(graph.title))
        )
        |> Enum.max_by(&score(&1, graph, category), fn -> nil end)

      Map.merge(entry, %{
        preview: preview && Map.take(preview, [:id, :kind, :text, :username, :user_id]),
        people: Enum.map(people, &Map.take(&1, [:username, :avatar]))
      })
    end)
  end

  defp score(node, graph, category) do
    text = node.text
    other = !is_nil(node.user_id) && node.user_id != graph.author_id
    human = node.kind in ["question", "user"]
    latest = category == "active" && node.id == graph.activity_id && human

    owner = category == :profile and node.user_id == graph.author_id

    {latest, owner, human, node.kind == "answer", String.length(text) >= 28,
     !String.starts_with?(text, "Please explain:"), other, String.ends_with?(text, "?"),
     node.kind == "user", !String.ends_with?(text, "…"), -abs(String.length(text) - 98), node.id}
  end

  defp excerpt(body) do
    text =
      body
      |> String.split(~r/\n+Regarding:/, parts: 2)
      |> hd()
      |> String.replace(~r/^(?:\s*#+\s*[^\n]+\n+)+/, "")
      |> String.replace(~r/!?\[([^\]]+)\]\([^)]+\)/u, "\\1")
      |> String.replace(
        ~r/^(?:\*\*)?(?:Direct Answer and Core Definition|Direct Answer)(?:\*\*)?\s*/i,
        ""
      )
      |> String.replace(~r/(^\s*[#>]+\s*|\*\*|__|`)/mu, "")
      |> String.replace(~r/\s+/u, " ")
      |> String.trim()

    if String.length(text) <= 172 do
      text
    else
      prefix = String.slice(text, 0, 169)

      case Regex.run(~r/^(.{40,}[.!?])\s/u, prefix) do
        [_, sentence] -> sentence
        _ -> String.replace(prefix, ~r/\s+\S*$/u, "") <> "…"
      end
    end
  end
end
