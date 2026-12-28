defmodule Kantele.World.RoomActions.Huashan.Vetoes do
  @moduledoc """
  华山区 `valid_leave` 特化（经 `Kantele.World.Room.check_exit_vetoes/4` 调用，`#64`）：

  - `bingqifang`：背包中竹剑（`zhujian`）超过 1 把 → 拒绝带走；
  - `chaopath2`：往 `eastup` 且施戴子在场 → 非华山派或实战经验 < 100000 拦路，
    并广播 `{:vision, ...}` 台词；
  - `xiaolu2`：往 `east` 进小筑 → 累加小筑 `person_inside` 并排 300 秒强制开门；
  - `xiuxishi`：往 `west` 离开 → 递减 `person_inside`；
  - `shandong`：往 `in` 进入山洞 → 附 `{:text, ...}` 过洞文案；
  - `square` / `laojun`：高根明 `beg_huashan` 奸细喝退、劳德诺华山剑宗 `southup` 悔意门。

  `buwei1` / `laojun` / `square` / `xiaowu` 的守卫放行由 UCL `behavior = "guarded_exit"`
  + `Kantele.Npc.Guarder.permit_pass/1` 承接；`chufang` 的汤/饭留客由 UCL
  `valid_leave` 承接。
  """

  alias Kantele.World.Item, as: ItemDef
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Huashan.{Common, DoorTimer}
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers

  def check(%{id: "huashan:bingqifang"}, _context, mover, _dir) do
    count =
      (Map.get(mover, :inventory) || [])
      |> Enum.count(fn inst ->
        item = ItemDef.instance_item(inst)
        ItemDef.matches?(item, "zhujian")
      end)

    if count > 1 do
      {:deny, "这位#{NpcHelpers.respect(mover)}别那麽贪心，带走一把竹剑就够啦。\n"}
    else
      :allow
    end
  end

  def check(%{id: "huashan:chaopath2"}, _context, mover, "eastup") do
    if shidaizi_present?() do
      family = (mover.meta && mover.meta.family) || %{}

      cond do
        Map.get(family, :name) != "华山派" ->
          effects = [
            {:vision, "施戴子伸手拦住$N，道：抱歉，上面是两位长老清修之处，这位#{NpcHelpers.respect(mover)}请止步！\n"}
          ]

          {:deny, "看来施戴子不会让你过去。\n", effects: effects}

        Common.combat_exp(mover) < 100_000 ->
          effects = [
            {:vision, "施戴子伸手拦住$N，道：止步！上面是两位长老清修之处，你虽然是本派弟子，但是学艺不精，不能拜见！\n"}
          ]

          {:deny, "看来施戴子不会让你过去。\n", effects: effects}

        true ->
          :allow
      end
    else
      :allow
    end
  end

  # 高根明 `permit_pass`（d/huashan/npc/gao-genming.c）：劳德诺 `relay_emote`
  # 给华山剑宗拜师者写 `beg_huashan = 1`，未讨饶闯广场即被喝退。
  def check(%{id: "huashan:square"}, _context, mover, dir)
      when dir in ["northeast", "east", "north"] do
    if Common.truthy?(Map.get(Common.temp(mover), "beg_huashan")) do
      effects = [
        {:vision, "高根明眼睛一弹，对$N喝道：“你乱跑个啥？是奸细么？”\n"}
      ]

      {:deny, "看来高根明不打算让你过去。\n", effects: effects}
    else
      :allow
    end
  end

  # 劳德诺 `permit_pass`（d/huashan/npc/lao-denuo.c:80-94）：华山剑宗弟子
  # 向 `southup` 走须先向劳德诺乞讨（beg_huashan）表悔意，否则被劝回。
  def check(%{id: "huashan:laojun"}, _context, mover, "southup") do
    family = (mover.meta && mover.meta.family) || %{}
    fam = Map.get(family, :family_name) || Map.get(family, :name)

    if fam == "华山剑宗" and not Common.truthy?(Map.get(Common.temp(mover), "beg_huashan")) do
      effects = [
        {:vision,
         "劳德诺劝道：家师有交代，剑宗廿五年前就离开华山了，自认不是华山弟子了。\n我虽是老好人，这位#{NpcHelpers.respect(mover)}还是请回吧。\n"}
      ]

      {:deny, "看来劳德诺不打算让你过去。\n", effects: effects}
    else
      :allow
    end
  end

  def check(%{id: "huashan:xiaolu2"}, _context, _mover, "east") do
    DoorTimer.add_person_inside()
    DoorTimer.schedule_force_open()
    :allow
  end

  def check(%{id: "huashan:xiuxishi"}, _context, _mover, "west") do
    DoorTimer.remove_person_inside()
    :allow
  end

  def check(%{id: "huashan:shandong"}, _context, _mover, "in") do
    {:allow,
     effects: [
       {:text, "\n你进入山洞，只觉四周漆黑一片，你一直不停地往前走… \n不久，穿过了山洞，只见前方却是悬崖峭壁。\n\n"}
     ]}
  end

  def check(_room, _context, _mover, _dir), do: :allow

  defp shidaizi_present? do
    "huashan:chaopath2"
    |> Room.npc_characters_by_id()
    |> List.wrap()
    |> Enum.any?(fn char ->
      Map.get(char, :id) == "huashan_shidaizi" or
        "shi daizi" in (get_in(char, [:meta, :aliases]) || [])
    end)
  end
end
