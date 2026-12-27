defmodule Kantele.World.XiyuCaihuaAccept do
  @moduledoc """
  采花子 `accept_object/2`（`d/xiyu/npc/caihua.c`）：

  ```c
  int accept_object(object me, object obj)
  {
      mapping myfam;
      myfam = (mapping)me->query("family");
      if (! myfam || myfam["family_name"] != "星宿派") {
          command("say 少跟我套近乎。");
      } else {
          if (! obj->query("money_id")) {
              if (me->query("gender") == "女性") {
                  command("kiss " + me->query("id"));
                  command("say 想不到师姐也有这个爱好。");
              } else {
                  command("bow " + me->query("id"));
                  command("say 多谢师兄。");
              }
              command("say 唉，那小妞昨天晚上被不知道哪个混蛋救走了。");
              command("say 不过洞内倒是很清净，你可以进去睡一觉。");
              me->set_temp("marks/花", 1);
          } else {
              command("thank " + me->query("id"));
              command("say 钱我有的是，你还是给我点别的什么吧。");
          }
      }
      return 1;
  }
  ```

  全部分支 `return 1`（收下物品）。非星宿派仅一句拒绝闲话；星宿派送非钱币
  置 `marks/花 = 1`（对应 `xiyu:xxh6` 进逍遥洞的门）并播报 kiss/bow 表情
  与两句台词；送钱币则 thank + 「钱我有的是」。

  `kiss` / `bow` / `thank` 的文案取自 LPC `emoted.o` 中对应表情定义。
  """

  alias Kalevala.Event
  alias Kantele.Item, as: KItem
  alias Kantele.World.Items
  alias Kantele.World.RoomActions.Helpers

  @mark "marks/花"

  @say_outside "采花子说道：少跟我套近乎。\n"
  @kiss "{npc}轻轻地捧起{name}的脸，给了{name}一个无限温柔的吻。\n"
  @bow "{npc}对着{name}作了个揖。\n"
  @thank "{npc}对{name}表示衷心的感谢。\n"
  @say_sister "采花子说道：想不到师姐也有这个爱好。\n"
  @say_brother "采花子说道：多谢师兄。\n"
  @say_gone "采花子说道：唉，那小妞昨天晚上被不知道哪个混蛋救走了。\n"
  @say_rest "采花子说道：不过洞内倒是很清净，你可以进去睡一觉。\n"
  @say_money "采花子说道：钱我有的是，你还是给我点别的什么吧。\n"

  def handle(conn, npc, item_instance, data, _from_name) do
    room_id =
      Map.get(data, :npc_room_id) || Map.get(npc, :room_id) ||
        Map.get(Map.get(conn, :character) || %{}, :room_id)
    family = Map.get(data, :from_family_name)
    gender = Map.get(data, :from_gender)

    {conn, mark} =
      if family != "星宿派" do
        {Helpers.broadcast_vision(conn, room_id, @say_outside), nil}
      else
        if currency?(item_instance) do
          lines = [@thank, @say_money]
          {Enum.reduce(lines, conn, &Helpers.broadcast_vision(&2, room_id, &1)), nil}
        else
          first =
            if gender == "女性", do: [@kiss, @say_sister], else: [@bow, @say_brother]

          lines = first ++ [@say_gone, @say_rest]
          {Enum.reduce(lines, conn, &Helpers.broadcast_vision(&2, room_id, &1)), 1}
        end
      end

    payload =
      Map.merge(
        %{
          ok: true,
          instance_id: Map.get(item_instance, :id),
          message: ""
        },
        if(is_nil(mark), do: %{}, else: %{temp_set: %{@mark => mark}})
      )

    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end

    conn
  end

  defp currency?(%{item_id: item_id}) do
    case Items.get(item_id) do
      {:ok, item} when is_map(item) -> KItem.is_currency?(item)
      _ -> false
    end
  end

  defp currency?(_), do: false
end
