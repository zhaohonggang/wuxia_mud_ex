defmodule Kantele.World.RoomActions.Xiakedao.Vetoes do
  @moduledoc """
  侠客岛区 `valid_leave` 特化（经 `Kantele.World.Room.check_exit_vetoes/4` 调用）：

  - `chashi`：往 `east` 时若玩家怀里揣着「香茶」（或 `mi tao`）且房内有「童子」，
    随机 2 选 1 拦下：0 提示「童子把嘴一撇…」；1 广播「童子对$N鞠了个躬…」
    并阻止移动。其余放行路径清除 `marks/sit` 与 `tea_cup` 两个 temp。
  - `midao5`/`midao7`/`shidong10`：从 `out` 离开时先给本人一句私有提示，再正常
    移动（LPC `tell_object` + `::valid_leave`）。

  拦下且带副作用用 `{:deny, msg, effects: effects}`（不重定向），由 `room.ex`
  映射为 `:exit_vetoed` 的变体，经 `MoveEvent.abort` 下发 `trap/effect`；
  放行但带私有提示用 `{:allow, effects: [{:text, ...}]}`，由 `check_vetoes`
  下发副作用后继续原出口移动。
  """

  alias Kantele.World.RoomActions.Helpers

  @sit_key "marks/sit"
  @tea_cup_key "tea_cup"

  def check(%{id: "xiakedao:chashi"}, context, mover, dir) do
    cond do
      dir == "east" and carrying_forbidden?(mover) and tongzi_present?(context) ->
        if :rand.uniform(2) == 1 do
          {:deny, "童子把嘴一撇：吃饱了喝足了还不够，临走怀里还揣上一些！\n", effects: []}
        else
          {:deny, "",
           effects: [
             {:vision, "童子对$N鞠了个躬：岛主吩咐，饮食不得带出茶房。"}
           ]}
        end

      true ->
        {:allow, effects: [{:delete_temp, @sit_key}, {:delete_temp, @tea_cup_key}]}
    end
  end

  def check(%{id: "xiakedao:midao5"}, _context, _mover, "out") do
    {:allow, effects: [{:text, "\n你走出了秘密通道，神秘地出现在内厅之中。\n\n"}]}
  end

  def check(%{id: "xiakedao:midao7"}, _context, _mover, "out") do
    {:allow, effects: [{:text, "你走出了秘密通道，神秘地出现在大厅之中。\n"}]}
  end

  def check(%{id: "xiakedao:shidong10"}, _context, _mover, "out") do
    {:allow, effects: [{:text, "你走出了石洞，神秘地出现在大厅之中。\n"}]}
  end

  def check(_room, _context, _mover, _dir), do: :allow

  # LPC `present("xiang cha", this_player()) || present("mi tao", this_player())`
  # （mitao 的 id 为 shuimi tao/shuimi/tao，故 "mi tao" 实际不会命中，忠实保留）
  defp carrying_forbidden?(mover) do
    Helpers.carries?(mover, "xiang cha") or Helpers.carries?(mover, "mi tao")
  end

  defp tongzi_present?(context) do
    Enum.any?(Map.get(context, :characters) || [], fn c ->
      meta = Map.get(c, :meta) || %{}
      aliases = List.wrap(Map.get(meta, :aliases) || []) |> Enum.map(&to_string/1)
      id = to_string(Map.get(c, :id) || "")

      Map.get(c, :name) == "童子" or
        "tongzi" in aliases or
        "tong zi" in aliases or
        id == "xiakedao:tongzi"
    end)
  end
end
