defmodule DialecticWeb.GridNavigation do
  alias Dialectic.Learning

  def assign_return(socket, params) do
    context =
      case params do
        %{"learning" => path} -> learning_context(socket.assigns[:current_user], path)
        %{"community" => path} -> community_context(path)
        %{"profile" => path} -> profile_context(path)
        _ -> socket.assigns[:grid_return]
      end

    Phoenix.Component.assign(socket, :grid_return, context)
  end

  def with_return(params, nil), do: Keyword.drop(params, [:learning, :community, :profile])

  def with_return(params, context) do
    params |> with_return(nil) |> Keyword.put(context.kind, context.path)
  end

  defp learning_context(nil, _path), do: nil

  defp learning_context(user, path) when is_binary(path) and byte_size(path) <= 4096 do
    case URI.parse(path) do
      %URI{scheme: nil, host: nil, path: "/my/learning", fragment: nil, query: query} ->
        params =
          URI.decode_query(query || "")
          |> Map.take(~w(collection saved q include_subfolders add sort))

        collection = Learning.get_collection(user, params["collection"])

        if is_nil(params["collection"]) || collection do
          query = URI.encode_query(params)

          %{
            kind: :learning,
            path: "/my/learning" <> if(query == "", do: "", else: "?" <> query),
            label: if(collection, do: collection.name, else: "My Learning")
          }
        end

      _ ->
        nil
    end
  rescue
    ArgumentError -> nil
  end

  defp learning_context(_user, _path), do: nil

  defp profile_context(path) when is_binary(path) and byte_size(path) <= 2048 do
    with %URI{scheme: nil, host: nil, fragment: nil, path: "/u/" <> user, query: query} <-
           URI.parse(path),
         true <- Regex.match?(~r/\A[a-zA-Z0-9_-]{1,64}\z/, user) do
      filters = URI.decode_query(query || "") |> Map.take(~w(topic q page)) |> URI.encode_query()

      %{
        kind: :profile,
        label: user,
        path: "/u/" <> user <> if(filters == "", do: "", else: "?" <> filters)
      }
    else
      _ -> nil
    end
  rescue
    ArgumentError -> nil
  end

  defp profile_context(_), do: nil

  defp community_context(path) when is_binary(path) and byte_size(path) <= 4096 do
    case URI.parse(path) do
      %URI{scheme: nil, host: nil, path: "/community", fragment: nil, query: query} ->
        query =
          URI.decode_query(query || "")
          |> Map.take(~w(category tag search size sort page))
          |> URI.encode_query()

        %{
          kind: :community,
          path: "/community" <> if(query == "", do: "", else: "?" <> query),
          label: "Community"
        }

      _ ->
        nil
    end
  rescue
    ArgumentError -> nil
  end

  defp community_context(_path), do: nil
end
