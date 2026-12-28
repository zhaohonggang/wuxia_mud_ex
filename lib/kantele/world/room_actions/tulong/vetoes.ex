defmodule Kantele.World.RoomActions.Tulong.Vetoes do
  @moduledoc """
  屠龙区 `valid_leave` 特化（经 `Kantele.World.Room.check_exit_vetoes/4` 调用）：

  - `daobian`：未砸船（`dao` temp）禁止往 `east` 进会场；砸船后白龟寿在场则
    广播喝斥 + 白龟寿与四名教众开战并拦住向东去路。
  - `was_dadian` / `was_houdian` / `was_lou2` / `was_lou3`：十八金刚按方向
    喊话拦路（上楼「哪里走？滚下来！」，其余「哪里逃？纳命来！」）。
  - `was_damen`：往 `in` 且千夫长在场 → 喝斥 + 千夫长与四名蒙古官兵开战并
    拦住寺门。
  - `was_dayuan`：往 `north` 且赵一伤在场 → 喝斥 + 神箭八雄开战并拦住北路。

  副作用经 `{:deny, msg, effects: effects}` 带回：`:vision` 为房间广播，
  `:npc_kill` 由 `Room.check_vetoes/5` 转成 NPC 侧 `combat/attack` 事件
  （等价 LPC `ob->kill_ob(me)`）。社交动作 `tnnd` / `slap3` 在本引擎无定义，
  按原版静默。
  """

  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room

  @dao_temp "dao"

  def check(%{id: "tulong:daobian"}, _context, mover, "east") do
    if not truthy?(PlayerMeta.get_temp(mover.meta, @dao_temp)) do
      {:deny, "一进了会场就是生死之斗，还是先砸了他们的船(break boat)以防不测。\n"}
    else
      case find_char("tulong:daobian", "bai guishou") do
        nil ->
          :allow

        bai ->
          effects = [
            {:vision, "#{bai.name}喝道：{npc}，去死吧！\n"},
            {:npc_kill, "bai guishou"},
            {:npc_kill, "jiao zhong"},
            {:npc_kill, "jiao zhong 2"},
            {:npc_kill, "jiao zhong 3"},
            {:npc_kill, "jiao zhong 4"}
          ]

          {:deny, "向东的路被白龟寿拦住了。\n", effects: effects}
      end
    end
  end

  def check(%{id: "tulong:was_dadian"}, _context, _mover, dir)
      when dir in ["north", "south", "west", "east"] do
    case find_char("tulong:was_dadian", "bo seng") do
      nil ->
        :allow

      _bo ->
        msg =
          if dir == "north" do
            "钹僧齐声喝道：哪里走？滚下来！\n"
          else
            "钹僧齐声喝道：哪里逃？纳命来！\n"
          end

        {:deny, msg}
    end
  end

  def check(%{id: "tulong:was_damen"}, _context, _mover, "in") do
    case find_char("tulong:was_damen", "qianfu zhang") do
      nil ->
        :allow

      qianfu ->
        effects = [
          {:vision, "#{qianfu.name}喝道：乱党贼子，敢在这里撒野？去死吧！\n"},
          {:npc_kill, "qianfu zhang"},
          {:npc_kill, "guan bing 1"},
          {:npc_kill, "guan bing 2"},
          {:npc_kill, "guan bing 3"},
          {:npc_kill, "guan bing 4"}
        ]

        {:deny, "大门被蒙古兵挡住了。\n", effects: effects}
    end
  end

  def check(%{id: "tulong:was_dayuan"}, _context, _mover, "north") do
    case find_char("tulong:was_dayuan", "zhao yishang") do
      nil ->
        :allow

      zhao ->
        effects = [
          {:vision, "#{zhao.name}喝道：在这里也敢乱闯？去死吧！\n"},
          {:npc_kill, "zhao yishang"},
          {:npc_kill, "qian erbai"},
          {:npc_kill, "sun sanhui"},
          {:npc_kill, "li sicui"},
          {:npc_kill, "zhou wushu"},
          {:npc_kill, "wu liupo"},
          {:npc_kill, "zheng qimie"},
          {:npc_kill, "wang bashuai"}
        ]

        {:deny, "向北的路被神箭八雄拦住了。\n", effects: effects}
    end
  end

  def check(%{id: "tulong:was_houdian"}, _context, _mover, dir) when dir in ["up", "south"] do
    case find_char("tulong:was_houdian", "dao seng") do
      nil ->
        :allow

      _ ->
        msg =
          if dir == "up" do
            "刀僧齐声喝道：哪里走？滚下来！\n"
          else
            "刀僧齐声喝道：哪里逃？纳命来！\n"
          end

        {:deny, msg}
    end
  end

  def check(%{id: "tulong:was_lou2"}, _context, _mover, dir) when dir in ["up", "down"] do
    case find_char("tulong:was_lou2", "zhang seng") do
      nil ->
        :allow

      _ ->
        msg =
          if dir == "up" do
            "杖僧齐声喝道：哪里走？滚下来！\n"
          else
            "杖僧齐声喝道：哪里逃？纳命来！\n"
          end

        {:deny, msg}
    end
  end

  def check(%{id: "tulong:was_lou3"}, _context, _mover, dir) when dir in ["up", "down"] do
    case find_char("tulong:was_lou3", "jian seng") do
      nil ->
        :allow

      _ ->
        msg =
          if dir == "up" do
            "剑僧齐声喝道：哪里走？滚下来！\n"
          else
            "剑僧齐声喝道：哪里逃？纳命来！\n"
          end

        {:deny, msg}
    end
  end

  def check(_room, _context, _mover, _dir), do: :allow

  # 在场 NPC 由房间进程快照提供；单测可注入 conn.private.room.characters。
  defp find_char(room_id, alias_) do
    chars = Room.npc_characters_by_id(room_id) |> List.wrap()
    Enum.find(chars, &alias?(&1, alias_))
  end

  defp alias?(%{meta: %{aliases: aliases}}, alias_) when is_list(aliases),
    do: alias_ in Enum.map(aliases, &to_string/1)

  defp alias?(%{name: name}, alias_) when is_binary(name) and is_binary(alias_),
    do: String.downcase(name) == alias_

  defp alias?(_, _), do: false

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
