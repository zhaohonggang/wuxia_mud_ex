defmodule ExVenture.Repo.Migrations.AddChannelsToCharacterMetadata do
  use Ecto.Migration

  def up do
    alter table(:character_metadata) do
      # LPC `query("channels")` 收听频道列表（cmds/std/tune.c + channeld.c 自动 tune）
      add(:channels, {:array, :string}, default: [])
    end
  end

  def down do
    alter table(:character_metadata) do
      remove(:channels)
    end
  end
end
