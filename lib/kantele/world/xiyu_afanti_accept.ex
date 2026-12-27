defmodule Kantele.World.XiyuAfantiAccept do
  @moduledoc """
  阿凡提 `accept_object/2`（`d/xiyu/npc/afanti.c`）：

  ```c
  int accept_object(object who, object ob)
  {
      if ((string)ob->query("id") != "mao lv") return 0;
      write(CYN "\\n阿凡提笑得嘴都合不上了，说：多谢这位" +
            RANK_D->query_respect(who) + "的帮助。\\n" NOR);
      if (who->query("score") < 100) {
          who->add("score", 15 + random(15));
          tell_object(who, HIC "你的江湖阅历提高了。\\n" NOR);
      }
      destruct(ob);
      return 1;
  }
  ```

  注：LPC 全库没有任何对象的 id 为 `"mao lv"`，故该分支在原版即不可达；
  此处仍按原版完整实现（UCL `accept` 规则 `kind = "xiyu_maolv"`，
  `name = "mao lv"`），一旦有对应物品即可生效。
  """

  alias Kalevala.Event
  alias Kantele.World.Item
  alias Kantele.World.Items
  alias Kantele.World.NpcActions.Helpers, as: NpcHelpers

  @mao_lv "mao lv"

  def handle(_conn, _npc, item_instance, data, _from_name) do
    if matches_mao_lv?(item_instance) do
      respect =
        NpcHelpers.respect(%{
          id: Map.get(data, :from_id),
          attributes: %{},
          meta: %{gender: Map.get(data, :from_gender)}
        })

      score = Map.get(data, :from_score, 0) || 0
      bonus = if score < 100, do: 15 + :rand.uniform(15) - 1, else: 0

      message =
        "\n阿凡提笑得嘴都合不上了，说：多谢这位#{respect}的帮助。\n" <>
          (if bonus > 0, do: "你的江湖阅历提高了。\n", else: "")

      payload =
        Map.merge(
          %{
            ok: true,
            instance_id: Map.get(item_instance, :id),
            message: message
          },
          (if bonus > 0, do: %{stats_delta: %{score: bonus}}, else: %{})
        )

      case Map.get(data, :reply_to) do
        pid when is_pid(pid) ->
          send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

        _ ->
          :ok
      end
    else
      case Map.get(data, :reply_to) do
        pid when is_pid(pid) ->
          send(pid, %Event{
            from_pid: self(),
            topic: "give_character_object/result",
            data: %{ok: false, reason: "阿凡提不肯要。"}
          })

        _ ->
          :ok
      end
    end

    :ok
  end

  defp matches_mao_lv?(%{item_id: item_id}) do
    item_id == @mao_lv or
      case Items.get(item_id) do
        {:ok, item} when is_map(item) ->
          Item.matches?(item, @mao_lv)

        _ ->
          false
      end
  end

  defp matches_mao_lv?(_), do: false
end
