defmodule Kantele.World.ItemDrinks do
  @moduledoc """
  逐物品自定义 `drink` 行为（LPC 物品 `init()` 里 `add_action("do_drink", "drink")` 的移植）。

  与 `Kantele.World.ItemStudy` 同构，按**物品定义 id** 派发，返回
  `{:done, conn}` 或 `:fallback`（交回 `DrinkCommand` 通用流程）。

  当前收录：`kunlun:items.xiangcha`（`d/kunlun/obj/xiangcha.c::do_drink`），
  与通用 `only_do_effect` 路径的差异是：忙/战斗门、5 点精回复（上限 `eff_jing`
  → ex 用 `max_jing`）、`set("value", 0)`、战斗中 `start_busy(2)`。
  """

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.{CommandView, Combat, ConditionEvent, LearnGate, Records, Stats}
  alias Kantele.World.Item.Consumable
  alias Kantele.World.RoomActions.Helpers

  @doc "按物品定义 id 派发自定义饮用；无自定义行为返回 `:fallback`。"
  def drink(conn, instance, item, character) do
    case handler(Map.get(item, :id)) do
      nil -> :fallback
      fun -> fun.(conn, instance, item, character)
    end
  end

  defp handler("kunlun:xiangcha"), do: &__MODULE__.KunlunXiangcha.drink/4
  defp handler("kunlun:items.xiangcha"), do: &__MODULE__.KunlunXiangcha.drink/4
  defp handler("sky:shenjiu"), do: &__MODULE__.SkyShenjiu.drink/4
  defp handler("sky:items.shenjiu"), do: &__MODULE__.SkyShenjiu.drink/4
  defp handler("xueshan:cha"), do: &__MODULE__.XueshanCha.drink/4
  defp handler("xueshan:items.cha"), do: &__MODULE__.XueshanCha.drink/4
  defp handler("wudang:xiangcha"), do: &__MODULE__.WudangXiangcha.drink/4
  defp handler("wudang:items.xiangcha"), do: &__MODULE__.WudangXiangcha.drink/4
  # #62 侠客岛：清茶（only_do_effect + can_drink）/ 玄冰碧火酒（do_drink）
  defp handler("xiakedao:qingcha"), do: &__MODULE__.XiakedaoQingcha.drink/4
  defp handler("xiakedao:items.qingcha"), do: &__MODULE__.XiakedaoQingcha.drink/4
  defp handler("xiakedao:jiu"), do: &__MODULE__.XiakedaoJiu.drink/4
  defp handler("xiakedao:items.jiu"), do: &__MODULE__.XiakedaoJiu.drink/4
  defp handler(_), do: nil

  defmodule KunlunXiangcha do
    @moduledoc "`d/kunlun/obj/xiangcha.c::do_drink`：香茶（余量 2，补水 25，回精 5）。"

    import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

    @busy "你上一个动作还没有完成。\n"
    @full "你已经喝太多了，再也灌不下一滴水了。\n"
    @last_vision "$N端起雕花小杯，把剩下的香茶一饮而尽。\n一股香气直入心脾，$N觉得精神好多了。\n"
    @sip_vision "$N端起杯香茶，有滋有味地品了几口。\n一股香气直入心脾，$N觉得精神好多了。\n"

    def drink(conn, instance, item, character) do
      meta = Map.get(item, :meta) || %{}
      combat = character.meta.combat || %Combat{}
      vitals = character.meta.vitals || %{}

      cond do
        Combat.busy?(combat) ->
          {:done, fail(conn, @busy)}

        (vitals.water || 0) >= Kantele.Feature.Damage.max_water_capacity(character) ->
          {:done, fail(conn, @full)}

        true ->
          apply_drink(conn, character, instance, item, meta, combat, vitals)
      end
    end

    defp apply_drink(conn, character, instance, item, meta, combat, vitals) do
      supply = Map.get(meta, :drink_supply) || 25
      count = Consumable.count(item, instance, :remaining) || 0
      remaining = count - 1

      vitals = %{vitals | water: (vitals.water || 0) + supply}

      # LPC `eff_jing`：ex Vitals 无 eff_* 字段，用 max_jing 作为回精上限。
      eff_jing = vitals.max_jing || 0
      jing = vitals.jing || 0

      vitals =
        if jing < eff_jing do
          %{vitals | jing: min(jing + 5, eff_jing)}
        else
          vitals
        end

      combat =
        if Combat.fighting?(combat) do
          Combat.start_busy(combat, 2)
        else
          combat
        end

      character = %{
        character
        | meta: %{character.meta | vitals: vitals, combat: combat}
      }

      # LPC `set("value", 0)`：值改在实例上（不污染全局物品定义）。
      instance_meta = Map.put(Map.get(instance, :meta) || %{}, "value", 0)
      instance = %{instance | meta: instance_meta}

      inventory =
        if remaining < 1 do
          Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
        else
          Enum.map(List.wrap(character.inventory), fn inst ->
            if inst.id == instance.id,
              do: Consumable.put_count(instance, :remaining, remaining),
              else: inst
          end)
        end

      character = %{character | inventory: inventory}
      Records.save(character)

      vision = if remaining < 1, do: @last_vision, else: @sip_vision

      conn =
        conn
        |> put_character(character)
        |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
        |> Helpers.render_to_player(String.replace(vision, "$N", "你"))
        |> prompt(CommandView, "prompt", %{})

      {:done, conn}
    end

    defp fail(conn, text) do
      conn
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defmodule SkyShenjiu do
    @moduledoc "`d/sky/obj/shenjiu.c::do_eat`：天乙神酒（29/30 普通女儿红，1/30 全满 + 醉酒）。"

    import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

    @busy "急什么，小心别噎着了。\n"
    @ordinary "$N喝了几口，却发现瓶内所装不过是普通的女儿红。\n"
    @special "$N一仰头，将天乙神酒喝了下去，精神顿时为之一振。\n"

    def drink(conn, instance, _item, character) do
      cond do
        Combat.busy?(character.meta.combat) ->
          {:done, fail(conn, @busy)}

        true ->
          roll = Map.get(conn.private, :sky_shenjiu_roll)
          lucky? = if is_integer(roll), do: roll <= 1, else: :rand.uniform(30) <= 1
          apply_drink(conn, character, instance, lucky?)
      end
    end

    defp apply_drink(conn, character, instance, false) do
      conn =
        conn
        |> Helpers.broadcast_vision(character.room_id, @ordinary, exclude_actor: true)
        |> Helpers.render_to_player(String.replace(@ordinary, "$N", "你"))
        |> destroy_instance(character, instance)
        |> prompt(CommandView, "prompt", %{})

      {:done, conn}
    end

    defp apply_drink(conn, character, instance, true) do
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
        | meta: %{character.meta | vitals: vitals, stats: stats, combat: combat}
      }

      Records.save(character)

      level = 500 + :rand.uniform(500) - 1
      duration = 500 + :rand.uniform(500) - 1

      conn =
        conn
        |> put_character(character)
        |> Helpers.broadcast_vision(character.room_id, @special, exclude_actor: true)
        |> Helpers.render_to_player(String.replace(@special, "$N", "你"))
        |> destroy_instance(character, instance)
        |> ConditionEvent.grant("drunk", %{
          "level" => level,
          "id" => character.id,
          "duration" => duration
        })
        |> prompt(CommandView, "prompt", %{})

      {:done, conn}
    end

    defp destroy_instance(conn, character, instance) do
      character = %{
        character
        | inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)
      put_character(conn, character)
    end

    defp fail(conn, text) do
      conn
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defmodule XueshanCha do
    @moduledoc "`d/xueshan/obj/cha.c::do_effect`：奶茶（余量 5，补水 60，回气 50）。"

    import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

    alias Kantele.Feature.Damage, as: DamageFeature

    @full "你已经喝太多了，再也灌不下一滴水了。\n"
    @sip_vision "$N端起奶茶，“咕咚咕咚”喝了几口，觉得体力充沛多了。\n"
    @last_vision "$N“咕咚咕咚”将剩下的奶茶一饮而尽，只觉得一股力量涌了上来。\n"

    def drink(conn, instance, item, character) do
      vitals = character.meta.vitals || %{}

      if (vitals.water || 0) >= DamageFeature.max_water_capacity(character) do
        {:done, fail(conn, @full)}
      else
        apply_drink(conn, character, instance, item, vitals)
      end
    end

    defp apply_drink(conn, character, instance, item, vitals) do
      meta = Map.get(item, :meta) || %{}
      supply = Map.get(meta, :drink_supply) || 60
      count = Consumable.count(item, instance, :remaining) || 5
      remaining = count - 1

      vitals = %{vitals | water: (vitals.water || 0) + supply}
      character = %{character | meta: %{character.meta | vitals: vitals}}
      {:ok, character} = DamageFeature.receive_heal(character, :qi, 50)

      instance_meta = Map.put(Map.get(instance, :meta) || %{}, "value", 0)
      instance = %{instance | meta: instance_meta}

      inventory =
        if remaining < 1 do
          Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
        else
          Enum.map(List.wrap(character.inventory), fn inst ->
            if inst.id == instance.id,
              do: Consumable.put_count(instance, :remaining, remaining),
              else: inst
          end)
        end

      character = %{character | inventory: inventory}
      Records.save(character)

      vision = if remaining < 1, do: @last_vision, else: @sip_vision

      conn =
        conn
        |> put_character(character)
        |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
        |> Helpers.render_to_player(String.replace(vision, "$N", "你"))
        |> prompt(CommandView, "prompt", %{})

      {:done, conn}
    end

    defp fail(conn, text) do
      conn
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defmodule WudangXiangcha do
    @moduledoc "`d/wudang/obj/xiangcha.c::do_effect`：香茶（余量 2，补水 25，回精 5）。"

    import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

    alias Kantele.Character.{Combat, CommandView}
    alias Kantele.World.Item.Consumable
    alias Kantele.World.RoomActions.Helpers
    alias Kantele.Feature.Damage, as: DamageFeature

    @busy "你上一个动作还没有完成。\n"
    @full "你已经喝太多了，再也灌不下一滴水了。\n"
    @last_vision "$N端起雕花小杯，把剩下的香茶一饮而尽。\n一股香气直入心脾，$N觉得精神好多了。\n"
    @sip_vision "$N端起杯香茶，有滋有味地品了几口。\n一股香气直入心脾，$N觉得精神好多了。\n"

    def drink(conn, instance, item, character) do
      meta = Map.get(item, :meta) || %{}
      combat = character.meta.combat || %Combat{}
      vitals = character.meta.vitals || %{}

      cond do
        Combat.busy?(combat) ->
          {:done, fail(conn, @busy)}

        (vitals.water || 0) >= DamageFeature.max_water_capacity(character) ->
          {:done, fail(conn, @full)}

        true ->
          apply_drink(conn, character, instance, item, meta, combat, vitals)
      end
    end

    defp apply_drink(conn, character, instance, item, meta, combat, vitals) do
      supply = Map.get(meta, :drink_supply) || 25
      count = Consumable.count(item, instance, :remaining) || 2
      remaining = count - 1

      vitals = %{vitals | water: (vitals.water || 0) + supply}

      # 回精 5（上限 eff_jing；ex 无 eff_jing 字段，以 max_jing 作为回精上限）
      eff_jing = vitals.max_jing || 0
      jing = vitals.jing || 0
      vitals = if jing < eff_jing, do: %{vitals | jing: min(jing + 5, eff_jing)}, else: vitals

      combat = if Combat.fighting?(combat), do: Combat.start_busy(combat, 2), else: combat

      character = %{character | meta: %{character.meta | vitals: vitals, combat: combat}}

      instance_meta = Map.put(Map.get(instance, :meta) || %{}, "value", 0)
      instance = %{instance | meta: instance_meta}

      inventory =
        if remaining < 1 do
          Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
        else
          Enum.map(List.wrap(character.inventory), fn inst ->
            if inst.id == instance.id,
              do: Consumable.put_count(instance, :remaining, remaining),
              else: inst
          end)
        end

      character = %{character | inventory: inventory}
      Records.save(character)

      vision = if remaining < 1, do: @last_vision, else: @sip_vision

      conn =
        conn
        |> put_character(character)
        |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
        |> Helpers.render_to_player(String.replace(vision, "$N", "你"))
        |> prompt(CommandView, "prompt", %{})

      {:done, conn}
    end

    defp fail(conn, text) do
      conn
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defmodule XiakedaoQingcha do
    @moduledoc """
    `d/xiakedao/obj/qingcha.c::do_effect`：清茶（余量 2，补水 25，回精 5）。

    与 `WudangXiangcha` 同构，但**无 busy 前置门**（LPC `do_effect` 只判水满），
    战斗中 `start_busy(2)`；文案为「端起杯清茶…」/「端起镂花小杯…」。
    """
    import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

    alias Kantele.Character.{Combat, CommandView}
    alias Kantele.Feature.Damage, as: DamageFeature

    @full "你已经喝太多了，再也灌不下一滴水了。\n"
    @sip_vision "$N端起杯清茶，有滋有味地品了几口。\n一种清爽的感觉直入心脾，$N觉得精神好多了。\n"
    @last_vision "$N端起镂花小杯，把剩下的清茶一饮而尽。\n真是沁人心脾，$N觉得精神好多了。\n"

    def drink(conn, instance, item, character) do
      vitals = character.meta.vitals || %{}

      if (vitals.water || 0) >= DamageFeature.max_water_capacity(character) do
        {:done, fail(conn, @full)}
      else
        apply_drink(conn, character, instance, item, vitals)
      end
    end

    defp apply_drink(conn, character, instance, item, vitals) do
      meta = Map.get(item, :meta) || %{}
      supply = Map.get(meta, :drink_supply) || 25
      count = Consumable.count(item, instance, :remaining) || 2
      remaining = count - 1

      vitals = %{vitals | water: (vitals.water || 0) + supply}
      eff_jing = vitals.max_jing || 0
      jing = vitals.jing || 0
      vitals = if jing < eff_jing, do: %{vitals | jing: min(jing + 5, eff_jing)}, else: vitals

      combat = character.meta.combat || %Combat{}
      combat = if Combat.fighting?(combat), do: Combat.start_busy(combat, 2), else: combat
      character = %{character | meta: %{character.meta | vitals: vitals, combat: combat}}

      instance_meta = Map.put(Map.get(instance, :meta) || %{}, "value", 0)
      instance = %{instance | meta: instance_meta}

      inventory =
        if remaining < 1 do
          Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
        else
          Enum.map(List.wrap(character.inventory), fn inst ->
            if inst.id == instance.id,
              do: Consumable.put_count(instance, :remaining, remaining),
              else: inst
          end)
        end

      character = %{character | inventory: inventory}
      Records.save(character)

      vision = if remaining < 1, do: @last_vision, else: @sip_vision

      conn =
        conn
        |> put_character(character)
        |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
        |> Helpers.render_to_player(String.replace(vision, "$N", "你"))
        |> prompt(CommandView, "prompt", %{})

      {:done, conn}
    end

    defp fail(conn, text) do
      conn
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  defmodule XiakedaoJiu do
    @moduledoc """
    `d/xiakedao/obj/jiu.c::do_drink`：玄冰碧火酒（首饮寒战上 `xuanbing-jiu` 条件，
    再饮升内力并累加 `skybook/item/xuanbingjiu`）。

    忙时提示「急什么，小心别噎着了。」；两种分支都销毁整瓶酒。
    """
    import Kalevala.Character.Conn, only: [put_character: 2, render: 4, prompt: 4]

    alias Kantele.Character.{Combat, CommandView, ConditionEvent, LearnGate, Records, Stats}

    @busy "急什么，小心别噎着了。\n"
    @drink "$N一仰头，将整瓶玄冰碧火酒喝了下去。\n"
    @chill "突然间$N脸色忽的一变，冷不丁打几个寒战。\n"
    @warm "$N一声长吁，体内阴阳真气相互交替，白雾蒸腾而起。\n"
    @skybook_key "skybook/item/xuanbingjiu"

    def drink(conn, instance, _item, character) do
      if Combat.busy?(character.meta.combat || %Combat{}) do
        {:done, fail(conn, @busy)}
      else
        apply_drink(conn, instance, character)
      end
    end

    defp apply_drink(conn, instance, character) do
      env = character.meta.env || %{}
      first? = not truthy?(Map.get(env, @skybook_key))

      conn =
        conn
        |> Helpers.broadcast_vision(character.room_id, @drink, exclude_actor: true)
        |> Helpers.render_to_player(String.replace(@drink, "$N", "你"))

      conn =
        if first? do
          conn
          |> Helpers.broadcast_vision(character.room_id, @chill, exclude_actor: true)
          |> Helpers.render_to_player(String.replace(@chill, "$N", "你"))
          |> ConditionEvent.grant("xuanbing-jiu", %{
            "duration" => 50 + :rand.uniform(50) - 1,
            "id" => character.id
          })
        else
          stats = character.meta.stats || %Stats{}
          {stats, _} = LearnGate.improve_skill(stats, "force")

          stats =
            if Stats.mapped(stats, "force") == "luohan-fumogong" do
              {stats, _} = LearnGate.improve_skill(stats, "luohan-fumogong")
              stats
            else
              stats
            end

          env = Map.put(env, @skybook_key, (Map.get(env, @skybook_key) || 0) + 1)
          combat = Combat.start_busy(character.meta.combat || %Combat{}, 6)

          character = %{
            character
            | meta: %{character.meta | stats: stats, env: env, combat: combat}
          }

          put_character(conn, character)
          |> Helpers.broadcast_vision(character.room_id, @warm, exclude_actor: true)
          |> Helpers.render_to_player(String.replace(@warm, "$N", "你"))
        end

      # destruct(this_object())：两种分支都销毁整瓶酒
      character = Helpers.current(conn)

      character = %{
        character
        | inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)
      {:done, prompt(put_character(conn, character), CommandView, "prompt", %{})}
    end

    defp truthy?(v), do: not (is_nil(v) or v == false or v == 0 or v == "")

    defp fail(conn, text) do
      conn
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end
end
