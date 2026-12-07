defmodule Kantele.World.SnakeInit do
  @moduledoc """
  LPC `inherit/char/snake.c init()` 的 ex 实装（咬人前自动开战）。

  原 LPC：

      void init()
      {
          object me, ob;

          ::init();
          if (!interactive(me = this_player()))
                  return;

          // 自动攻击蛇毒奇巧等级不高且没有带雄黄的玩家
          if ((int)me->query_skill("shedu-qiqiao", 1) < 100 &&
              !(ob = present("xionghuang", this_player())))
          {
                  remove_call_out("kill_ob");
                  call_out("kill_ob", 0, me);
          }

          remove_call_out("disappear");
          call_out("disappear", 15);
      }

  ## 为什么是 `call_out` 形态

  LPC 的 `init()` 在「任一 living 与蛇互见」时触发，既包含玩家进屋
  （`MoveEvent.npc_init/2` 路径），也包含蛇 `move()` 进玩家所在房间
  （`SpawnController.init/2` / `wushe-qu` 召蛇路径）。两条路径都以
  `NpcActions.CallOut.schedule/5` 把本模块投回蛇进程，0 拍后执行
  `kill_ob/2`——与 LPC `call_out("kill_ob", 0, me)` 同形，也保证
  `NpcAttack.kill_ob/2` 从**蛇**进程发双向 `combat/start`。

  ## `disappear` 分支

  LPC `snake.c` 自己没有 `disappear/0`（它 inherit `NPC`，`npc.c` 只 inherit
  `CHARACTER` + `F_CLEAN_UP`；`disappear/0` 只定义在 `quarry.c` / `insect.c`），
  且 quarry 版也只对 `query("owner")` 存在的猎物生效。故野生蛇的
  `call_out("disappear", 15)` 在 LPC 里是空回调，ex 侧不发明「15 秒消失」。
  """

  alias Kantele.Character.Stats
  alias Kantele.World.NpcActions.{CallOut, NpcAttack}
  alias Kantele.World.Room

  # LPC `me->query_skill("shedu-qiqiao", 1) < 100`
  @shedu_threshold 100

  @doc "LPC `snake->is_snake()`：只处理带 is_snake 标记的模板实例"
  def snake?(character) when is_map(character) do
    meta = Map.get(character, :meta) || %{}
    env = Map.get(meta, :env) || Map.get(meta, "env") || %{}

    Map.get(env, "is_snake") == 1 or Map.get(env, :is_snake) == 1
  end

  def snake?(_), do: false

  @doc """
  NPC `init()` 的 0 拍回调（`npc/call-out` 事件入口）。

  - `player_ref` 为 nil 时，扫房间里所有角色，对符合条件的玩家逐一 kill_ob
    （蛇自己 move 进屋的路径）；
  - 传 ref 时只处理该玩家（玩家进屋触发的路径）。
  """
  def kill_ob(conn, player_ref \\ nil) do
    snake = conn.character

    if snake?(snake) do
      targets =
        case player_ref do
          nil ->
            Room.npc_characters_by_id(Map.get(snake, :room_id))
            |> Enum.filter(&player?/1)

          ref when is_map(ref) ->
            [ref]
            |> Enum.filter(&player?/1)

          _ ->
            []
        end

      Enum.each(targets, fn player ->
        if shedu_low?(player) and not has_xionghuang?(player) do
          NpcAttack.kill_ob(ref(snake), ref(player))
        end
      end)
    end

    conn
  end

  @doc "安排一次 `call_out(\"kill_ob\", 0, me)`；返回 `:ok` 或 `{:error, :no_process}`"
  def schedule(npc, player_ref \\ nil) do
    CallOut.schedule(npc, __MODULE__, :kill_ob, 0, [player_ref])
  end

  @doc "LPC `present(\"xionghuang\", this_player())` 的 ex 判定"
  def has_xionghuang?(character) when is_map(character) do
    character
    |> Map.get(:inventory, [])
    |> List.wrap()
    |> Enum.any?(fn instance ->
      item_id = to_string(Map.get(instance, :item_id) || "")
      name = to_string(Map.get(instance, :name) || "")

      String.contains?(item_id, "xionghuang") or String.contains?(name, "雄黄")
    end)
  end

  def has_xionghuang?(_), do: false

  @doc "LPC `(int)me->query_skill(\"shedu-qiqiao\", 1) < 100`"
  def shedu_low?(character) when is_map(character) do
    meta = Map.get(character, :meta) || %{}
    stats = Map.get(meta, :stats) || Map.get(meta, "stats") || %{}

    Stats.skill(stats, "shedu-qiqiao") < @shedu_threshold
  end

  def shedu_low?(_), do: true

  defp player?(%{id: id}) when is_binary(id), do: String.starts_with?(id, "player:")
  defp player?(_), do: false

  defp ref(%{id: id, pid: pid, name: name, room_id: room_id}) do
    %{id: id, pid: pid, name: name, room_id: room_id}
  end

  defp ref(_), do: nil
end
