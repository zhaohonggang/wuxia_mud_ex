defmodule Kantele.Repo.Migrations.CreateBoardNotes do
  use Ecto.Migration

  def change do
    create table(:board_notes) do
      add :board_id, :string, null: false
      add :title, :string, null: false
      add :author, :string, null: false
      add :time, :integer, null: false
      add :msg, :text, null: false, default: ""

      timestamps()
    end

    create index(:board_notes, [:board_id])
    create index(:board_notes, [:board_id, :time])
  end
end
