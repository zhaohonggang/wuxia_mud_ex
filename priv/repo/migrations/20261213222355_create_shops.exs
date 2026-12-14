defmodule ExVenture.Repo.Migrations.CreateShops do
  use Ecto.Migration

  def change do
    create table(:shops) do
      add(:shop_id, :string, null: false)
      add(:owner_id, :string, default: "<<VOID_SHOP>>", null: false)
      add(:shop_type, :integer, default: 0, null: false)
      add(:goods, :map, default: %{}, null: false)
      add(:invite, :map, default: %{}, null: false)
      add(:ban, {:array, :string}, default: [], null: false)
      add(:balance, :integer, default: 0, null: false)
      add(:vendor_score, :integer, default: 0, null: false)

      timestamps()
    end

    create(unique_index(:shops, [:shop_id]))
  end
end
