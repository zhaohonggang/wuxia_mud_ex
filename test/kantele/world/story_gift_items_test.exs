defmodule Kantele.World.StoryGiftItemsTest do
  @moduledoc """
  剧情赠礼物品 id 必须能在世界数据里解析到（2026-12-21 回归守卫）。
  
  背景：7 个赠礼模块此前传的都是**无区前缀的裸 id**（`gift/str2` / `book/guigu` /
  `misc/xuantie-ling` 等），而 `Kantele.World.Items` 的缓存键是 `"\#{zone.id}:\#{key}"`，
  裸 id 查不到 → `Kantele.World.Item.fetch/1` 回落「未知物品」占位、`sys` 频道也会播
  「赠品未知物品（...）」。同时这些裸 id 对应的 `liuxi:*` 物品是 Q3 时期自建的同名替代品，
  并非 LPC 源文件转换产物。
  
  本测试加载真实世界数据，确认每个剧情模块的 `item_id/0` 都能在世界里找到定义，
  且名称/描述与 LPC 源一致（防止再次退回裸 id 或自建替代品）。
  """

  use ExUnit.Case, async: true

  alias Kantele.World.Loader
  alias Kantele.World.Story.{Bizhen, Guanzhang, Guigu, Laojun, Liandan, Mengzi, Nanji}

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp find(world, id), do: Enum.find(world.items, &(&1.id == id))

  describe "剧情赠礼物品均可在世界数据中解析（非「未知物品」占位）" do
    test "七个赠礼模块的 item_id/0 均存在且带区前缀", %{world: world} do
      for mod <- [Bizhen, Guigu, Mengzi, Guanzhang, Laojun, Liandan, Nanji] do
        id = mod.item_id()
        assert String.contains?(id, ":"), "#{inspect(mod)} 的 item_id 缺少区前缀：#{id}"
        assert find(world, id), "#{inspect(mod)} 掉落物 #{id} 不在世界数据里"
      end
    end

    test "物品名称与 LPC 源一致", %{world: world} do
      expected = [
        {Bizhen, "玄铁令"},
        {Guigu, "鬼谷神算"},
        {Mengzi, "「孟子」"},
        {Guanzhang, "白虎赐元丹"},
        {Laojun, "青龙炼睿丹"},
        {Liandan, "朱雀玲珑丹"},
        {Nanji, "玄武铸骨丹"}
      ]

      for {mod, name} <- expected do
        item = find(world, mod.item_id())
        assert item, "缺少 #{mod.item_id()}"
        assert item.name == name
      end
    end

    test "旧裸 id 不再作为剧情掉落物使用" do
      bare = [
        "gift/str2",
        "gift/int2",
        "gift/dex2",
        "gift/con2",
        "book/guigu",
        "book/mengzi",
        "misc/xuantie-ling"
      ]

      ids = Enum.map([Bizhen, Guigu, Mengzi, Guanzhang, Laojun, Liandan, Nanji], & &1.item_id())
      assert Enum.all?(ids, &String.contains?(&1, ":"))
      refute Enum.any?(bare, &(&1 in ids))
    end

    test "玄铁令落在 tulong 区（LPC /d/tulong/tulong/obj/xuantie-ling）", %{world: world} do
      item = find(world, "tulong:xuantie_ling")
      assert item
      assert item.name == "玄铁令"
      assert "xuantie ling" in (item.meta.aliases || [])
    end

    test "鬼谷神算 / 孟子 是可研习书册（meta.book）", %{world: world} do
      guigu = find(world, "clone_lib:guigu")
      assert guigu.meta.book.skill == "mathematics"

      mengzi = find(world, "clone_lib:mengzi")
      assert mengzi.meta.book.skill == "literate"
    end
  end
end
