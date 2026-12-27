defmodule Kantele.World.ItemActions.TiezhangWumuYishuDu do
  @moduledoc """
  铁掌帮「武穆遗书」（`tiezhang:wumu_yishu`）的 `do_du`（`add_action("do_du", "du")`）。

  LPC 原文（`d/tiezhang/obj/wumu-yishu.c`）：

      int do_du(string arg)
      {
              object me = this_player();
              if (!id(arg))
                  return 0;
              if ((int)this_player()->query("mark/+int"))
              {
                  write("这可真是一部兵法奇书呀！！！\\n");
              }
              else
              {
                  me->add("int", 1);
                  write(HIY"你随手翻阅，但见一字一句之间，无不阐明临阵对敌的妙法，不禁大声赞叹！\\n"NOR);
                  write(HIR"你的悟性提高了！\\n"NOR);
                  this_player()->set("mark/+int", 1);
              }
              return 1;
      }

  ## 移植要点

  - `query("mark/+int")` 读 `meta.env` 路径（`TreeMap.query`），非 0 为真。
  - 首次研读：`add("int", 1)`（`meta.stats.int + 1`）+ `set("mark/+int", 1)`
    （`TreeMap.set(env, ["mark", "+int"], 1)`），并输出两行文案。
  - 已读过：只输出「这可真是一部兵法奇书呀！！！」。
  """

  use Kantele.World.ItemAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Records
  alias Kantele.Util.TreeMap
  alias Kantele.World.Item
  alias Kantele.World.RoomActions.Helpers

  @read_text "你随手翻阅，但见一字一句之间，无不阐明临阵对敌的妙法，不禁大声赞叹！\n"
  @int_text "你的悟性提高了！\n"
  @rare_text "这可真是一部兵法奇书呀！！！\n"

  @impl true
  def run(conn, %{trailing: arg, item: item}) do
    if is_binary(arg) and String.trim(arg) != "" and Item.matches?(item, arg) do
      read_book(conn)
    else
      :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp read_book(conn) do
    character = Helpers.current(conn)
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}

    if truthy?(TreeMap.query(env, ["mark", "+int"])) do
      Helpers.render_to_player(conn, @rare_text)
    else
      stats = Map.get(meta, :stats)
      stats = if is_map(stats), do: Map.update(stats, :int, 1, &((&1 || 0) + 1)), else: stats
      env = TreeMap.set(env, ["mark", "+int"], 1)
      character = %{character | meta: %{meta | stats: stats, env: env}}
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.render_to_player(@read_text)
      |> Helpers.render_to_player(@int_text)
    end
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
