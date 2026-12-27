defmodule Kantele.NPC.BaituoTrainer do
  @moduledoc """
  白驼山教练 `accept_fight`（`d/baituo/npc/trainer.c`）。

  LPC 原文：

      if (ob->query("born_family") != "欧阳世家") {
              command("shake");
              command("say 哪里来的家伙居然敢来白驼山添乱？");
              return 0;
      }
      command("say 这个…你还是自己去练习吧。");
      return 1;

  `cmds/std/fight.c` 对 `accept_fight() == 0` 发
  `notify_fail("看起来教练并不想跟你较量。\\n")`；`return 1` 则正常接战。
  """

  alias Kantele.Character.Family
  alias Kantele.World.Room

  @shake "{npc}摇了摇头。"
  @deny_line "教练说道：哪里来的家伙居然敢来白驼山添乱？"
  @accept_line "教练说道：这个…你还是自己去练习吧。"
  @deny "看起来教练并不想跟你较量。\n"

  def engage_decide(npc, attacker, "fight") do
    room = %Room{id: Map.get(npc, :room_id)}

    if ouyang_born?(attacker) do
      Room.tell_room(room, @accept_line <> "\n")
      :allow
    else
      Room.tell_room(room, @shake <> "\n")
      Room.tell_room(room, @deny_line <> "\n")
      {:deny, @deny}
    end
  end

  def engage_decide(_npc, _attacker, _type), do: :allow

  defp ouyang_born?(%{meta: %{born_family: born}}) when is_binary(born) do
    Family.name(%{name: born}) == "欧阳世家"
  end

  defp ouyang_born?(%{meta: %{family: family}}) when is_map(family) do
    Map.get(family, :born_family) == "欧阳世家" or Family.name(family) == "欧阳世家"
  end

  defp ouyang_born?(_), do: false
end
