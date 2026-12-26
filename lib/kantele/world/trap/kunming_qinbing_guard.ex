defmodule Kantele.World.Trap.KunmingQinbingGuard do
  @moduledoc """
  昆明王府亲兵 `valid_leave`（`d/kunming/wangfu.c`、`d/kunming/xizoulang1.c`）：

  ```c
  // wangfu.c
  if (dir == "north" && objectp(present("qin bing", environment(me))))
      return notify_fail("亲兵拦住你说道：王府大院，闲杂人等一律回避。\n");
  // xizoulang1.c
  if (dir == "west" && objectp(present("qin bing", environment(me))))
      return notify_fail("亲兵拦住你说道：王爷吩咐了，没有他的允许，任何人不得进入打扰。\n");
  ```

  两间房共用本模块，按房间 id 取对应方向与文案；亲兵以 `present("qin bing", ...)`
  的名字/别名判定在场（UCL `characters.qinbing.aliases` 含 `"qin bing"`）。
  与 `ZhongzhouMiaojiaHouting` 同构，走 trap 通道而不挂 `meta.guarder`，
  避免误激活 `check_enemy` / `kill_enemy` 行为。
  """

  @guard "qin bing"
  @rules %{
    "kunming:wangfu" => {"north", "亲兵拦住你说道：王府大院，闲杂人等一律回避。\n"},
    "kunming:xizoulang1" => {"west", "亲兵拦住你说道：王爷吩咐了，没有他的允许，任何人不得进入打扰。\n"}
  }

  def evaluate(_mover, dir, room) do
    case {Map.get(@rules, Map.get(room, :id)), guard_present?(room, @guard)} do
      {{^dir, msg}, true} -> {:block, msg, []}
      _ -> {:allow, []}
    end
  end

  defp guard_present?(room, guard_name) do
    characters = Map.get(room, :characters) || []
    characters = if is_map(characters), do: Map.values(characters), else: characters

    Enum.any?(characters, fn c ->
      Map.get(c, :name) == guard_name or
        guard_name in (Map.get(c, :aliases) || []) or
        guard_name in (Map.get(Map.get(c, :meta) || %{}, :aliases) || [])
    end)
  end
end
