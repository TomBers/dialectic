defmodule Dialectic.Repo.Migrations.CreateReadingPositions do
  use Ecto.Migration

  def change do
    create table(:reading_positions, primary_key: false) do
      add :user_id, references(:users, on_delete: :delete_all), primary_key: true

      add :graph_title,
          references(:graphs, column: :title, type: :string, on_delete: :delete_all),
          primary_key: true

      add :node_id, :string, null: false
      add :read_at, :utc_datetime, null: false
    end
  end
end
