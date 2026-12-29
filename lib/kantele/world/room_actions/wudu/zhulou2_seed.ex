defmodule Kantele.World.RoomActions.Wudu.Zhulou2Seed do
  @moduledoc """
  #65 LPC `d/wudu/obj/zhulou2.c::create()` 的 `clonep()` 分支：竹篓克隆时随机装草药。

  樵夫 `wudu:npc/qiaofu` 的 `carry_object("/d/wudu/obj/zhulou2")` 会在 NPC 出生时
  克隆一只竹篓，原版四档嵌套随机：

      if (random(10) > 8)        # 2/10：3 毒囊 + 2 断肠草 + 2 千年醉 + 腐骨草 + 穿心莲 + 蛇心子
      else if (random(10) > 6)   # 8/10 * 2/10：2 毒囊 + 断肠草 + 千年醉 + 腐骨草 + 穿心莲
      else if (random(10) > 4)   # 6/10 * 2/10：毒囊 + 千年醉 + 穿心莲
      else                       # 4.8/10：千年醉 + 穿心莲

  这里由 `Kantele.Character.Controllers.SpawnController.put_one/2` 在生成该物品实例时
  调用，把内容挂到实例（双写 `instance.meta["contents"]` 与嵌入层），不依赖房间进程。
  """

  alias Kalevala.World.Item.Instance
  alias Kantele.World.Container

  @branches %{
    rich: [
      "clone_lib:worm_dunang",
      "clone_lib:worm_dunang",
      "clone_lib:worm_dunang",
      "wudu:duanchang",
      "wudu:duanchang",
      "wudu:qianrizui",
      "wudu:qianrizui",
      "wudu:fugu",
      "wudu:chuanxin",
      "wudu:shexinzi"
    ],
    full: [
      "clone_lib:worm_dunang",
      "clone_lib:worm_dunang",
      "wudu:duanchang",
      "wudu:qianrizui",
      "wudu:fugu",
      "wudu:chuanxin"
    ],
    medium: [
      "clone_lib:worm_dunang",
      "wudu:qianrizui",
      "wudu:chuanxin"
    ],
    light: [
      "wudu:qianrizui",
      "wudu:chuanxin"
    ]
  }

  @doc "按 LPC 四档嵌套掷骰返回竹篓内物品 id 列表（可注入随机源便于测试）。"
  def roll(roll \\ &lpc_random/1)

  def roll(roll) do
    cond do
      roll.(10) > 8 -> @branches.rich
      roll.(10) > 6 -> @branches.full
      roll.(10) > 4 -> @branches.medium
      true -> @branches.light
    end
  end

  @doc "把随机内容装进一个 `%Instance{}`（双写容器两层）。"
  def seed(%Instance{} = instance, roll \\ &lpc_random/1) do
    children =
      case roll.(10) do
        n when n > 8 -> @branches.rich
        n when n > 6 -> @branches.full
        n when n > 4 -> @branches.medium
        _ -> @branches.light
      end
      |> Enum.map(fn item_id ->
        %Instance{
          id: Instance.generate_id(),
          item_id: item_id,
          created_at: DateTime.utc_now()
        }
      end)

    Container.place_contents(instance, children)
  end

  # LPC random(n) -> 0..n-1；:rand.uniform(n) - 1 保持同分布
  defp lpc_random(n) when is_integer(n) and n > 0, do: :rand.uniform(n) - 1
end
