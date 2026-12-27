defmodule Kantele.World.ItemEats do
  @moduledoc """
  逐物品自定义 `do_effect` 行为（LPC `only_do_effect = 1` 物品的 `do_effect(object me)`）。

  与 `Kantele.World.ItemDrinks` 同构，按**物品定义 id** 派发，返回
  `{:done, conn}` 或 `:fallback`（交回 `EatCommand` 通用流程）。

  当前收录：`sky:tianxiadan`（`d/sky/obj/tianxiadan.c::do_effect`）、
  `yanziwu:heiyugao`（`d/yanziwu/obj/heiyugao.c::do_effect`）、
  `meizhuang:zhuguo`（`d/meizhuang/obj/zhuguo.c::do_effect`）。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{CommandView, Combat, LearnGate, Records, Stats}
  alias Kantele.World.RoomActions.Helpers

  @doc "按物品定义 id 派发自定义服用；无自定义行为返回 `:fallback`。"
  def eat(conn, instance, item, character) do
    case handler(Map.get(item, :id)) do
      nil -> :fallback
      fun -> fun.(conn, instance, item, character)
    end
  end

  defp handler("sky:tianxiadan"), do: &__MODULE__.SkyTianxiadan.eat/4
  defp handler("sky:items.tianxiadan"), do: &__MODULE__.SkyTianxiadan.eat/4
  defp handler("yanziwu:heiyugao"), do: &__MODULE__.YanziwuHeiyugao.eat/4
  defp handler("yanziwu:items.heiyugao"), do: &__MODULE__.YanziwuHeiyugao.eat/4
  defp handler("meizhuang:zhuguo"), do: &__MODULE__.MeizhuangZhuguo.eat/4
  defp handler("meizhuang:items.zhuguo"), do: &__MODULE__.MeizhuangZhuguo.eat/4
  defp handler("wudang:renshenguo"), do: &__MODULE__.WudangRenshenguo.eat/4
  defp handler("wudang:items.renshenguo"), do: &__MODULE__.WudangRenshenguo.eat/4
  defp handler("emei:pantao"), do: &__MODULE__.EmeiPantao.eat/4
  defp handler("emei:items.pantao"), do: &__MODULE__.EmeiPantao.eat/4
  defp handler("guanwai:renshen"), do: &__MODULE__.GuanwaiRenshen.eat/4
  defp handler("guanwai:items.renshen"), do: &__MODULE__.GuanwaiRenshen.eat/4
  defp handler("guanwai:shouwu"), do: &__MODULE__.GuanwaiShouwu.eat/4
  defp handler("guanwai:items.shouwu"), do: &__MODULE__.GuanwaiShouwu.eat/4
  defp handler(_), do: nil

  defmodule MeizhuangZhuguo do
    @moduledoc "`d/meizhuang/obj/zhuguo.c::do_effect`：朱果（qi=eff_qi、neili=max_neili + 销毁）。"

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.Records
    alias Kantele.World.RoomActions.Helpers

    @vision "$N吃下一颗朱果，只觉饥渴全消，一股暖流从丹田直冲上来。\n"

    def eat(conn, instance, _item, character) do
      vitals = Map.get(character.meta, :vitals) || %{}

      vitals = %{
        vitals
        | qi: vitals.max_qi || 0,
          neili: vitals.max_neili || 0
      }

      character = %{
        character
        | meta: %{character.meta | vitals: vitals},
          inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)

      {:done,
       conn
       |> put_character(character)
       |> Helpers.broadcast_vision(character.room_id, @vision)}
    end
  end

  defmodule YanziwuHeiyugao do
    @moduledoc "`d/yanziwu/obj/heiyugao.c::do_effect`：黑玉断续膏（curing jing 1000 / qi 2000 + 销毁）。"

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.Records
    alias Kantele.Feature.Damage

    @self_text "你只觉一股热流在七经八脉中循环了一个周天，立刻神采奕奕了！\n"

    def eat(conn, instance, _item, character) do
      {:ok, character} = Damage.receive_curing(character, :jing, 1000)
      {:ok, character} = Damage.receive_curing(character, :qi, 2000)

      character = %{
        character
        | inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)

      {:done,
       conn
       |> put_character(character)
       |> Helpers.render_to_player(@self_text)}
    end
  end

  defmodule SkyTianxiadan do
    @moduledoc "`d/sky/obj/tianxiadan.c::do_effect`：天霞神丹（忙门、全满、内力 +1、忙 6、销毁）。"

    import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

    @busy "急什么，小心别噎着了。\n"
    @vision "$N吃下一粒天霞神丹，再也感觉不到任何疲惫。\n"

    def eat(conn, instance, _item, character) do
      if Combat.busy?(character.meta.combat) do
        {:done, fail(conn, @busy)}
      else
        vitals = character.meta.vitals || %{}
        stats = character.meta.stats || %Stats{}

        vitals = %{
          vitals
          | qi: vitals.max_qi || 0,
            jing: vitals.max_jing || 0,
            jingli: vitals.max_jingli || 0,
            neili: vitals.max_neili || 0
        }

        {stats, _} = LearnGate.improve_skill(stats, "force")
        combat = Combat.start_busy(character.meta.combat || %Combat{}, 6)

        character = %{
          character
          | meta: %{
              character.meta
              | vitals: vitals,
                stats: stats,
                combat: combat,
                temp: Map.put(character.meta.temp || %{}, "last_eat/dan(full)", System.system_time(:second))
            },
            inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
        }

        Records.save(character)

        conn =
          conn
          |> put_character(character)
          |> Helpers.broadcast_vision(character.room_id, @vision, exclude_actor: true)
          |> Helpers.render_to_player(String.replace(@vision, "$N", "你"))
          |> prompt(CommandView, "prompt", %{})

        {:done, conn}
      end
    end

    defp fail(conn, text) do
      conn
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defmodule WudangRenshenguo do
    @moduledoc "`d/wudang/obj/renshenguo.c::do_effect`：人参果（max_neili +10 封顶，回满 neili/qi，销毁）。"

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.NeiliLimit
    alias Kantele.Character.Records
    alias Kantele.World.RoomActions.Helpers

    @vision "$N吃下一枚人参果，只觉得精神健旺，内力充沛，真气源源而生，甚至不再感到饥饿干渴。\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %{}
      stats = character.meta.stats || %{}

      max_neili = Map.get(vitals, :max_neili, 0) || 0
      limit = NeiliLimit.current(stats, character)

      new_max_neili =
        if max_neili < limit do
          min(max_neili + 10, limit)
        else
          max_neili
        end

      vitals = %{
        vitals
        | max_neili: new_max_neili,
          neili: new_max_neili,
          qi: vitals.max_qi || 0
      }

      character = %{
        character
        | meta: %{character.meta | vitals: vitals},
          inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)

      {:done,
       conn
      |> put_character(character)
      |> Helpers.broadcast_vision(character.room_id, @vision)}
    end
  end

  defmodule EmeiPantao do
    @moduledoc "`d/emei/obj/pantao.c::do_effect`：蟠桃（忙5-10秒，max_neili+30~60 封顶至 neili_limit，force+1，映射心法+1，销毁）。"

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.{Combat, LearnGate, NeiliLimit, Records, Stats}
    alias Kantele.World.RoomActions.Helpers

    @vision "$N三两口将手中的蟠桃嚼烂吞下，一张脸顿时胀得通红。\n"

    def eat(conn, instance, _item, character) do
      if Combat.busy?(character.meta.combat) do
        {:done, Helpers.render_to_player(conn, "你正忙着呢，等会儿再说。\n")}
      else
        stats = character.meta.stats || %{}
        vitals = character.meta.vitals || %{}
        combat = character.meta.combat || %Combat{}

        max_neili = Map.get(vitals, :max_neili, 0) || 0
        limit = NeiliLimit.current(stats, character)

        new_max_neili =
          if max_neili < limit do
            min(max_neili + 30 + :rand.uniform(30), limit)
          else
            max_neili
          end

        vitals = %{
          vitals
          | max_neili: new_max_neili,
            neili: new_max_neili
        }

        {stats, _} = LearnGate.improve_skill(stats, "force")

        force = Map.get(stats.mapped || %{}, "force")
        stats =
          if is_binary(force) do
            {stats2, _} = LearnGate.improve_skill(stats, force)
            stats2
          else
            stats
          end

        combat = Combat.start_busy(combat, 5 + :rand.uniform(5))

        character = %{
          character
          | meta: %{
              character.meta
              | vitals: vitals,
                stats: stats,
                combat: combat,
              },
            inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
        }

        Records.save(character)

        {:done,
         conn
         |> put_character(character)
         |> Helpers.broadcast_vision(character.room_id, @vision, exclude_actor: true)
         |> Helpers.render_to_player(String.replace(@vision, "$N", "你"))}
      end
    end
  end

  defmodule GuanwaiRenshen do
    @moduledoc "`d/guanwai/obj/renshen.c::do_effect`：老山参（max_neili>limit 时不可服，否则 max_neili +5 封顶，销毁）。"

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.{NeiliLimit, Records}
    alias Kantele.World.RoomActions.Helpers

    @vision "$N服下一棵老山参，只觉一股暖流从丹田升起，内力根基似乎更深厚了。\n"
    @blocked "你的内力根基已达上限，再服也无裨益。\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %{}
      stats = character.meta.stats || %{}
      max_neili = Map.get(vitals, :max_neili, 0) || 0
      limit = NeiliLimit.current(stats, character)

      cond do
        max_neili >= limit ->
          {:done, Helpers.render_to_player(conn, @blocked)}

        true ->
          new_max_neili = min(max_neili + 5, limit)
          vitals = %{vitals | max_neili: new_max_neili, neili: new_max_neili}

          character = %{
            character
            | meta: %{character.meta | vitals: vitals},
              inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
          }

          Records.save(character)

          {:done,
           conn
           |> put_character(character)
           |> Helpers.broadcast_vision(character.room_id, @vision, exclude_actor: true)
           |> Helpers.render_to_player(String.replace(@vision, "$N", "你"))}
      end
    end
  end

  defmodule GuanwaiShouwu do
    @moduledoc "`d/guanwai/obj/shouwu.c::do_effect`：何首乌（max_neili>limit 时不可服，否则 max_neili +5 封顶，销毁）。"

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.{NeiliLimit, Records}
    alias Kantele.World.RoomActions.Helpers

    @vision "$N服下一棵何首乌，只觉全身气血舒畅，内力根基似乎更深厚了。\n"
    @blocked "你的内力根基已达上限，再服也无裨益。\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %{}
      stats = character.meta.stats || %{}
      max_neili = Map.get(vitals, :max_neili, 0) || 0
      limit = NeiliLimit.current(stats, character)

      cond do
        max_neili >= limit ->
          {:done, Helpers.render_to_player(conn, @blocked)}

        true ->
          new_max_neili = min(max_neili + 5, limit)
          vitals = %{vitals | max_neili: new_max_neili, neili: new_max_neili}

          character = %{
            character
            | meta: %{character.meta | vitals: vitals},
              inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
          }

          Records.save(character)

          {:done,
           conn
           |> put_character(character)
           |> Helpers.broadcast_vision(character.room_id, @vision, exclude_actor: true)
           |> Helpers.render_to_player(String.replace(@vision, "$N", "你"))}
      end
    end
  end
end
