defmodule Kantele.World.GuiyunJiadingAccept do
  @moduledoc """
  归云庄家丁 `accept_object/2`（`d/guiyun/npc/jiading.c:26-37`）：

  ```c
  int accept_object(object who, object ob)
  {
      if ((string)ob->query("id")=="guiyun shuxin")
      {
          command("bow "+this_player()->query("id"));
          this_player()->set_temp("marks/guiyun", 1);
          write("家丁说道：" + RANK_D->query_respect(ob) + "原来是少庄主的朋友，快快请进。\n");
          return 1;
      }
      return 0;
  }
  ```

  收下陆冠英的引荐书信（`guiyun:xin`，别名 `guiyun shuxin`），给赠予者写
  `marks/guiyun = 1`（对应 `Kantele.World.Trap.GuiyunGuards.damen/3` 的入庄放行）。
  其余物品拒收，走 `give` 的正常拒绝链。
  """

  alias Kalevala.Event
  alias Kantele.World.Items

  @letter "guiyun:xin"
  @letter_id "guiyun shuxin"
  @temp_key "marks/guiyun"
  @accept_msg "家丁说道：原来是少庄主的朋友，快快请进。\n"

  def handle(_conn, _npc, item_instance, data, _from_name) do
    if letter?(item_instance) do
      reply(data, %{
        ok: true,
        instance_id: Map.get(item_instance, :id),
        message: @accept_msg,
        temp_set: %{@temp_key => 1}
      })
    end

    :ok
  end

  defp letter?(%{item_id: item_id}) do
    item_id == @letter or
      case Items.get(item_id) do
        {:ok, item} when is_map(item) ->
          item_id == @letter_id or @letter_id in (Map.get(item, :aliases) || [])

        _ ->
          false
      end
  end

  defp letter?(_), do: false

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{from_pid: self(), topic: "give_character_object/result", data: payload})

      _ ->
        :ok
    end
  end
end
