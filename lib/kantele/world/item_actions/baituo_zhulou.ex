defmodule Kantele.World.ItemActions.BaituoZhulou do
  @moduledoc """
  白驼山竹篓（`d/baituo/obj/zhulou.c`）的 `catch`/`buzhuo`/`free`/`fang` 动作。

  LPC 原文门序（逐条核对）：

      int do_catch(string arg) {
          if (me->is_busy() || me->query_temp("pending/exercising"))
              return notify_fail("你现在正忙着呢。\\n");
          if (me->is_fighting())
              return notify_fail("先解决眼前的敌人再说吧。\\n");
          if (!arg) return notify_fail("你要捕捉什么？\\n");
          if (!objectp(snake = present(arg, me)) &&
              !objectp(snake = present(arg, environment(me))))
              return notify_fail("你要捕捉什么？\\n");
          if (snake->query("race") != "蛇类")
              return notify_fail("这竹篓是用来捉蛇的。\\n");
          if (obj->query("keeper") != me->query("id"))
              return notify_fail("这不是你的竹篓，还是别乱动的好。\\n");
          ... (who_breed / lord / bt_snake / snake->move(obj)) ...
      }

      int do_free(string arg) {
          if (!arg) return notify_fail("你想把什麽放出竹篓？\\n");
          if (me->is_busy()) return notify_fail("你正忙着呢。\\n");
          if (obj->query("keeper") != me->query("id"))
              return notify_fail("这不是你的竹篓，还是别乱动的好。\\n");
          ... (arg == "all" / present(arg, obj) / snake->move(environment(me))) ...
      }

  ## 已知差异（原版即不可达）

  全库 `grep -rn '"keeper"' C:/files/git/mud` 仅命中本文件两处读取，没有任何
  `set("keeper", ...)`：竹篓的 keeper 恒为 0，而玩家 `query("id")` 恒为非空字符串，
  故 `obj->query("keeper") != me->query("id")` 恒真；`who_breed` / `bt_snake` /
  `snake->move(obj)` / `all_inventory(obj)` 放蛇分支在原版永远不可达。
  ex 忠实实现所有可达门与 keeper 拒收文案；若将来有数据写入 keeper，仍按
  原版语义在 keeper 门后提示不可移植的「活蛇进容器」分支（EX 无角色进物品容器）。
  """

  use Kantele.World.ItemAction

  alias Kantele.Character.Combat
  alias Kantele.Util.TreeMap
  alias Kantele.World.Room
  alias Kantele.World.Room.NameMatch
  alias Kantele.World.RoomActions.Helpers

  @busy "你现在正忙着呢。\n"
  @fighting "先解决眼前的敌人再说吧。\n"
  @what "你要捕捉什么？\n"
  @not_snake "这竹篓是用来捉蛇的。\n"
  @not_keeper "这不是你的竹篓，还是别乱动的好。\n"
  @free_what "你想把什麽放出竹篓？\n"
  @free_busy "你正忙着呢。\n"

  @impl true
  def run(conn, %{handler: handler, trailing: arg, item: item, instance: instance}) do
    arg = if is_binary(arg), do: String.trim(arg), else: ""

    case handler do
      "do_catch_zhulou" -> do_catch(conn, arg, item, instance)
      "do_free_zhulou" -> do_free(conn, arg, item, instance)
      _ -> :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp do_catch(conn, arg, item, instance) do
    character = Helpers.current(conn)
    combat = character.meta.combat || %Combat{}

    cond do
      Combat.busy?(combat) or exercising?(character) ->
        Helpers.render_to_player(conn, @busy)

      Combat.fighting?(combat) ->
        Helpers.render_to_player(conn, @fighting)

      arg == "" ->
        Helpers.render_to_player(conn, @what)

      true ->
        case find_snake(character, arg) do
          nil -> Helpers.render_to_player(conn, @what)
          snake -> catch_snake(conn, character, snake, item, instance)
        end
    end
  end

  defp catch_snake(conn, character, snake, item, instance) do
    if snake_race(snake) != "蛇类" do
      Helpers.render_to_player(conn, @not_snake)
    else
      keeper_check(conn, character, item, instance)
    end
  end

  defp do_free(conn, arg, item, instance) do
    character = Helpers.current(conn)

    cond do
      arg == "" ->
        Helpers.render_to_player(conn, @free_what)

      Combat.busy?(character.meta.combat || %Combat{}) ->
        Helpers.render_to_player(conn, @free_busy)

      true ->
        keeper_check(conn, character, item, instance)
    end
  end

  # LPC `obj->query("keeper") != me->query("id")`：全库没有 set("keeper")，恒拒。
  defp keeper_check(conn, character, item, instance) do
    keeper =
      Map.get(instance.meta || %{}, "keeper") ||
        Map.get(instance.meta || %{}, :keeper) ||
        Map.get(item.meta || %{}, :keeper)

    if keeper == character.id and not is_nil(keeper) do
      # 仅当后续数据真的给竹篓设置了 keeper 才会走到这里（LPC 原版不可达）。
      Helpers.render_to_player(conn, "竹篓已确认为你所有，但竹篓捕蛇链需要活蛇实体进容器，当前引擎不支持。\n")
    else
      Helpers.render_to_player(conn, @not_keeper)
    end
  end

  defp exercising?(character) do
    temp = Map.get(character.meta || %{}, :temp) || Map.get(character.meta || %{}, "temp") || %{}
    truthy?(TreeMap.query(temp, ["pending", "exercising"]))
  end

  defp find_snake(character, arg) do
    Room.npc_characters_by_id(character.room_id)
    |> Enum.find(fn npc -> NameMatch.matches?(npc, arg) end)
  end

  defp snake_race(npc) do
    meta = Map.get(npc, :meta) || %{}
    env = Map.get(meta, :env) || %{}

    Map.get(env, "race") || Map.get(env, :race) || Map.get(meta, :race) ||
      if Map.get(env, "is_snake") == 1 or
           String.contains?(to_string(Map.get(npc, :name, "")), "蛇"),
         do: "蛇类",
         else: nil
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
