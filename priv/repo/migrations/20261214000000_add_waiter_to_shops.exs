defmodule ExVenture.Repo.Migrations.AddWaiterToShops do
  use Ecto.Migration

  def change do
    alter table(:shops) do
      # LPC `waiter/long` / `waiter/nickname` / `waiter/title` / `waiter/name`
      # 由店主 `modify <项目> <内容>` 设置，随店铺一起存档。
      add(:waiter, :map, default: %{}, null: false)
    end
  end
end
