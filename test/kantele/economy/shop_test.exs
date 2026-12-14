defmodule Kantele.Economy.ShopTest do
  # 受监督的 Shop pid 跨测试常驻：Sandbox.allow 对同一 pid 二次调用返回
  # {:already, :allowed}，两种返回值都表示共享连接已生效。
  defp allow_shop_sandbox(pid) do
    case Ecto.Adapters.SQL.Sandbox.allow(ExVenture.Repo, self(), pid) do
      :ok -> :ok
      {:already, :allowed} -> :ok
    end
  end

  use ExUnit.Case, async: false

  alias Kantele.Economy.Shop
  alias Kantele.Economy.Shop.Schema
  alias ExVenture.Repo

  setup do
    # Shop 已由应用监督树常驻；测试只需共享本测试的 sandbox 连接并清 ETS 缓存。
    pid = Process.whereis(Shop)
    assert is_pid(pid)

    # Ecto SQL Sandbox：为测试进程检出连接，再允许 GenServer 进程共享同一连接。
    # 否则 GenServer 内的 Repo.insert/update 会抛 DBConnection.OwnershipError。
    # Sandbox.allow(repo, parent, allow)：parent 是检出连接的测试进程(self())，
    # allow 是被共享连接的 GenServer 进程(pid)。
    :ok = Ecto.Adapters.SQL.Sandbox.checkout(ExVenture.Repo)
    :ok = allow_shop_sandbox(pid)
    :ok = Shop.clear_cache!()

    on_exit(fn -> :ok end)

    :ok
  end

  describe "15 个店铺定义" do
    test "shop_count / 15 家" do
      assert Shop.shop_count() == 15
    end

    test "shop_definitions 返回 15 条，每条含 id/name/room_id/price" do
      defs = Shop.shop_definitions()
      assert length(defs) == 15

      Enum.each(defs, fn def ->
        assert is_binary(def.id)
        assert is_binary(def.name)
        assert is_binary(def.room_id)
        assert is_integer(def.price)
        assert def.price in [300, 500, 800]
        assert is_binary(def.lpc_id)
      end)
    end

    test "shop_definition 按 id 查询" do
      assert Shop.shop_definition("yangzhou_shop") ==
               %{
                 id: "yangzhou_shop",
                 lpc_id: "扬州",
                 name: "通天阁",
                 room_id: "yangzhou_shop",
                 price: 800
               }

      assert Shop.shop_definition("beijing_shop") ==
               %{
                 id: "beijing_shop",
                 lpc_id: "北京",
                 name: "聚宝堂",
                 room_id: "beijing_shop",
                 price: 500
               }

      # LPC `shop open 扬州` 用中文 city id 寻址
      assert Shop.shop_definition("扬州").id == "yangzhou_shop"
      assert Shop.shop_definition("nonexistent") == nil
    end

    test "price 落在 300~800 区间（与 LPC 一致）" do
      Enum.each(Shop.shop_definitions(), fn def ->
        assert def.price >= 300
        assert def.price <= 800
      end)
    end
  end

  describe "默认状态（S1 验收：owner=VOID_SHOP、shop_type=0、goods=空）" do
    test "void_shop / 无主占位符" do
      assert Shop.void_shop() == "<<VOID_SHOP>>"
    end

    test "default_state 全部缺省值" do
      state = Shop.default_state("yangzhou_shop")

      assert state.shop_id == "yangzhou_shop"
      assert state.owner_id == Shop.void_shop()
      assert state.shop_type == 0
      assert state.goods == %{}
      assert state.invite == %{}
      assert state.ban == []
      assert state.balance == 0
      assert state.vendor_score == 0
    end

    test "default_state 无效 id 返回 nil" do
      assert Shop.default_state(nil) == nil
      assert Shop.default_state(123) == nil
    end

    test "unowned? 判定" do
      assert Shop.unowned?(Shop.void_shop()) == true
      assert Shop.unowned?("player_a") == false
    end

    test "open? 判定" do
      assert Shop.open?(0) == false
      assert Shop.open?(1) == true
    end
  end

  describe "S2 持久化（落盘到 shops 表）" do
    test "save_shop / load_shop 往返不丢字段" do
      # 先通过 get_shop 把默认状态写入 ETS + DB
      assert {:ok, _default} = Shop.get_shop("yangzhou_shop")

      # 更新为自定义状态
      updates = %{
        owner_id: "player_zhang",
        shop_type: 1,
        goods: %{"cloth" => %{price: 100, num: 5}},
        invite: %{"player_li" => 90},
        ban: ["player_wang"],
        balance: 5000,
        vendor_score: 3
      }

      assert {:ok, _updated} = Shop.update_shop("yangzhou_shop", updates)

      # 从 DB 重新加载，验证持久化
      assert {:ok, loaded} = Shop.load_shop("yangzhou_shop")
      assert loaded.owner_id == "player_zhang"
      assert loaded.shop_type == 1
      assert loaded.balance == 5000
      assert loaded.vendor_score == 3
      assert loaded.goods == %{"cloth" => %{price: 100, num: 5}}
      assert loaded.invite == %{"player_li" => 90}
      assert loaded.ban == ["player_wang"]
    end

    test "get_shop 从 DB 加载（ETS 未命中时回落到 DB）" do
      # 先通过 get_shop 把默认状态写入 ETS + DB
      assert {:ok, _default} = Shop.get_shop("luoyang_shop")

      # 更新为自定义状态并持久化
      updates = %{
        owner_id: "player_li",
        shop_type: 1,
        balance: 12345,
        vendor_score: 0
      }

      assert {:ok, _updated} = Shop.update_shop("luoyang_shop", updates)

      # 清 ETS 缓存（不清 DB），模拟 ETS 未命中时从 DB 加载
      assert :ok = Shop.clear_cache!()

      assert {:ok, loaded} = Shop.get_shop("luoyang_shop")
      assert loaded.owner_id == "player_li"
      assert loaded.balance == 12345
      assert loaded.vendor_score == 0
    end

    test "init_shops 会填充缺失的 DB 记录为默认状态" do
      # 删除一家店铺的 DB 记录
      case Repo.get_by(Schema, shop_id: "kaifeng_shop") do
        %Schema{} = record -> Repo.delete(record)
        nil -> :ok
      end

      # 清 ETS 缓存，init_shops 会为缺失记录写入默认状态
      assert :ok = Shop.clear_cache!()

      assert :ok = Shop.init_shops()

      assert {:ok, record} = Shop.get_shop("kaifeng_shop")
      assert record.owner_id == Shop.void_shop()
      assert record.shop_type == 0
      assert record.goods == %{}
      assert record.balance == 0
    end

    test "update_shop 立即持久化，后续 get_shop 读到最新值" do
      assert {:ok, _} = Shop.get_shop("suzhou_shop")

      assert {:ok, _updated} = Shop.update_shop("suzhou_shop", %{balance: 7777})

      # 新开一个 get_shop 调用，应该读到已持久化的值
      assert {:ok, reloaded} = Shop.get_shop("suzhou_shop")
      assert reloaded.balance == 7777
    end

    test "load_shop 不存在的 shop_id 返回 :error" do
      assert {:error, :not_found} = Shop.load_shop("nonexistent_shop")
    end

    test "save_shop 不存在的 shop_id 返回 :error" do
      assert {:error, :not_found} = Shop.save_shop("nonexistent_shop")
    end
  end
end
