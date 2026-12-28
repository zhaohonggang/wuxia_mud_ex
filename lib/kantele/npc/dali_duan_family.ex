defmodule Kantele.NPC.DaliDuanFamily do
  @moduledoc """
  大理镇南王府段无畏 / 管家 / 家丁的 `accept_fight` / `checking` / `upgrade_title`
  （LPC `d/dali/npc/{duanwuwei,guanjia,jiading}.c`）。

  ## 三处 LPC 规则

  - `duanwuwei.c` / `guanjia.c`：`ob->query_skill("kurong-changong",1) < 30` 拒收；
    否则 `call_out("checking", 1, me, ob)`。
  - `jiading.c`：`!ob->query_temp("fight_ok")` 拒收，并 `delete_temp("fight_ok")`；
    否则 `call_out("checking", 1, me, ob)`（`fight_ok` 由 `ask_me` 即
    `Kantele.NPC.MeInquiries` 的「指点武功」分支置位）。
  - 三者 `checking` 同构：NPC 仍在战斗则 2 拍后重检；玩家不在同房则停；
    NPC `qi*100/max_qi <= 50` → 「青出於蓝胜於蓝…」+ 第二句，
    段无畏/管家置 `have_fight1 = 1`，家丁升头衔「大理镇南王府家臣」；
    否则玩家 `qi*100/max_qi < 50` → 「看来{respect}还得多加练习…」；其余停。

  UCL `engage.fight.handler = "Kantele.NPC.DaliDuanFamily"` 由
  `Kantele.Npc.EngageRule.decide/5` 分发；`checking` 由 `CallOut.schedule/5`
  在 NPC 宿主进程运行，玩家侧 meta 变更走 `character/meta_patch` 事件。
  """

  alias Kalevala.Event
  alias Kantele.Character.{Combat, PlayerMeta, Stats}
  alias Kantele.World.NpcActions.{CallOut, Helpers}
  alias Kantele.World.Room

  @praise "青出於蓝胜於蓝，不愧是大理段家的好弟子 ! 恭喜你了 !\n"
  @further "你的武功可以进一步深造了 !\n"
  @jiading_promote "你已经可以胜任大理家臣 !\n"
  @needs_practice "还得多加练习，方能在大理段家诸多弟子中出人头地 !\n"
  @jiading_title "大理镇南王府家臣"

  @doc "返回 `{:deny, msg}` 或 `:allow`（供 Kantele.Npc.EngageRule.decide/5 调用）。"
  def engage_decide(npc, attacker, "fight") do
    mode = mode_of(npc)

    cond do
      mode == :kurong_gate and Stats.skill(attacker_stats(attacker), "kurong-changong") < 30 ->
        {:deny, ""}

      mode == :jiading and !temp_truthy?(attacker, "fight_ok") ->
        {:deny, ""}

      true ->
        if mode == :fight_ok do
          patch_player(attacker, %{temp_delete: ["fight_ok"]})
        end

        CallOut.schedule(npc, __MODULE__, :checking, 1, [mode, attacker_ref(attacker)])
        :allow
    end
  end

  def engage_decide(_npc, _attacker, _type), do: :allow

  @doc "LPC `checking(object me, object ob)`（NPC 进程内 `call_out` 回调）。"
  def checking(conn, [mode, attacker]) do
    npc = conn.character
    room_id = Map.get(npc, :room_id)

    cond do
      Combat.fighting?(Map.get(npc.meta || %{}, :combat)) ->
        CallOut.schedule(npc, __MODULE__, :checking, 2, [mode, attacker])
        conn

      is_nil(attacker) or Map.get(attacker, :room_id) != room_id ->
        conn

      qi_pct_le?(npc, 50) ->
        if mode == :jiading do
          Room.tell_room(%{id: room_id}, @praise <> @jiading_promote)
          patch_player(attacker, %{title: upgrade_title(attacker, @jiading_title)})
        else
          Room.tell_room(%{id: room_id}, @praise <> @further)
          patch_player(attacker, %{temp_set: %{"have_fight1" => 1}})
        end

        conn

      qi_pct_lt?(attacker, 50) ->
        Room.tell_room(
          %{id: room_id},
          "看来" <> Helpers.respect(attacker) <> @needs_practice
        )

        conn

      true ->
        conn
    end
  end

  def checking(conn, _args), do: conn

  # ---- 私有辅助 ----

  defp mode_of(%{id: "dali:jiading"}), do: :jiading
  defp mode_of(%{id: "dali:duanwuwei"}), do: :kurong_gate
  defp mode_of(%{id: "dali:guanjia"}), do: :kurong_gate
  defp mode_of(%{name: "家丁"}), do: :jiading
  defp mode_of(_), do: :kurong_gate

  defp attacker_stats(attacker), do: Map.get(Map.get(attacker, :meta) || %{}, :stats) || %Stats{}

  defp temp_truthy?(character, key) do
    case PlayerMeta.get_temp(Map.get(character, :meta) || %{}, key) do
      nil -> false
      false -> false
      0 -> false
      _ -> true
    end
  end

  defp qi_pct_le?(character, pct) do
    vitals = Map.get(Map.get(character, :meta) || %{}, :vitals) || %{}
    qi = Map.get(vitals, :qi, 0) || 0
    max_qi = Map.get(vitals, :max_qi, 0) || 0
    max_qi > 0 and qi * 100 <= pct * max_qi
  end

  defp qi_pct_lt?(character, pct) do
    vitals = Map.get(Map.get(character, :meta) || %{}, :vitals) || %{}
    qi = Map.get(vitals, :qi, 0) || 0
    max_qi = Map.get(vitals, :max_qi, 0) || 0
    max_qi > 0 and qi * 100 < pct * max_qi
  end

  # LPC jiading.c::upgrade_title / clear_title：
  #   if (strsrch(arg, "大理镇南王府家丁") >= 0 || strsrch(arg, "大理镇南王府婢女") >= 0)
  #       arg = replace_string(arg, "大理镇南王府婢女",""); arg = replace_string(arg, "大理镇南王府家丁","");
  #   title = new_title + arg
  defp upgrade_title(character, new_title) do
    old = Map.get(Map.get(character, :meta) || %{}, :title) || ""

    cleared =
      old
      |> String.replace("大理镇南王府婢女", "")
      |> String.replace("大理镇南王府家丁", "")

    new_title <> cleared
  end

  defp attacker_ref(attacker) when is_map(attacker) do
    if is_pid(Map.get(attacker, :pid)) do
      Map.take(attacker, [:id, :name, :pid, :room_id, :meta])
    else
      nil
    end
  end

  defp attacker_ref(_), do: nil

  defp patch_player(attacker, patch) when is_map(attacker) do
    if pid = Map.get(attacker, :pid) do
      send(pid, %Event{
        from_pid: self(),
        topic: "character/meta_patch",
        data: patch
      })
    end

    :ok
  end

  defp patch_player(_, _), do: :ok
end
