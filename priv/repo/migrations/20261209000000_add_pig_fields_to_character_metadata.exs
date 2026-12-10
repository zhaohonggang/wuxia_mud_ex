defmodule ExVenture.Repo.Migrations.AddPigFieldsToCharacterMetadata do
  use Ecto.Migration

  def up do
    alter table(:character_metadata) do
      # 拱猪持久统计（inherit/room/pigroom.c after_hand）：
      # pig_played：参与局数；pig_score：累计盘分；pig_head：当猪次数。
      add(:pig_played, :integer, default: 0)
      add(:pig_score, :integer, default: 0)
      add(:pig_head, :integer, default: 0)
    end
  end

  def down do
    alter table(:character_metadata) do
      remove(:pig_played)
      remove(:pig_score)
      remove(:pig_head)
    end
  end
end
