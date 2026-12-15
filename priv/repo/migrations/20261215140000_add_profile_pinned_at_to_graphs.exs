defmodule Dialectic.Repo.Migrations.AddProfilePinnedAtToGraphs do
  use Ecto.Migration

  def change do
    alter table(:graphs) do
      add :profile_pinned_at, :utc_datetime_usec
    end
  end
end
