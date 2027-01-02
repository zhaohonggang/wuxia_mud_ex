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
  # #52 白驼山蛇胆粉（only_do_effect = 1）
  defp handler("baituo:fen"), do: &__MODULE__.BaituoFen.eat/4
  defp handler("baituo:items.fen"), do: &__MODULE__.BaituoFen.eat/4
  # #54 西域：三笑逍遥散 / 清心散（only_do_effect = 1）
  defp handler("xiyu:sanxiaosan"), do: &__MODULE__.XiyuSanxiaosan.eat/4
  defp handler("xiyu:items.sanxiaosan"), do: &__MODULE__.XiyuSanxiaosan.eat/4
  defp handler("xiyu:xxqingxin_san"), do: &__MODULE__.XiyuQingxinSan.eat/4
  defp handler("xiyu:items.xxqingxin_san"), do: &__MODULE__.XiyuQingxinSan.eat/4
  # #57 全真：龟苓膏 / 老山参 / 何首乌 / 茯苓（only_do_effect = 1）
  defp handler("quanzhen:gao"), do: &__MODULE__.QuanzhenGao.eat/4
  defp handler("quanzhen:items.gao"), do: &__MODULE__.QuanzhenGao.eat/4
  defp handler("quanzhen:shanshen"), do: &__MODULE__.QuanzhenShanshen.eat/4
  defp handler("quanzhen:items.shanshen"), do: &__MODULE__.QuanzhenShanshen.eat/4
  defp handler("quanzhen:shouwu"), do: &__MODULE__.QuanzhenShouwu.eat/4
  defp handler("quanzhen:items.shouwu"), do: &__MODULE__.QuanzhenShouwu.eat/4
  defp handler("quanzhen:fuling"), do: &__MODULE__.QuanzhenFuling.eat/4
  defp handler("quanzhen:items.fuling"), do: &__MODULE__.QuanzhenFuling.eat/4
  # #61 明教：大还丹 / 小还丹 / 金创药（均须混元一气功，bonze_drug 冷却）
  defp handler("mingjiao:dahuan_dan"), do: &__MODULE__.MingjiaoDahuanDan.eat/4
  defp handler("mingjiao:items.dahuan_dan"), do: &__MODULE__.MingjiaoDahuanDan.eat/4
  defp handler("mingjiao:xiaohuan_dan"), do: &__MODULE__.MingjiaoXiaohuanDan.eat/4
  defp handler("mingjiao:items.xiaohuan_dan"), do: &__MODULE__.MingjiaoXiaohuanDan.eat/4
  defp handler("mingjiao:jinchuang_yao"), do: &__MODULE__.MingjiaoJinchuangYao.eat/4
  defp handler("mingjiao:items.jinchuang_yao"), do: &__MODULE__.MingjiaoJinchuangYao.eat/4
  # #62 侠客岛：腐心草 / 腊八粥（only_do_effect = 1）
  defp handler("xiakedao:cao"), do: &__MODULE__.XiakedaoCao.eat/4
  defp handler("xiakedao:items.cao"), do: &__MODULE__.XiakedaoCao.eat/4
  defp handler("xiakedao:zhou"), do: &__MODULE__.XiakedaoZhou.eat/4
  defp handler("xiakedao:items.zhou"), do: &__MODULE__.XiakedaoZhou.eat/4
  # #66 长安：金创药 / 养精丹（only_do_effect = 1）
  defp handler("changan:jinchuang"), do: &__MODULE__.ChanganJinchuang.eat/4
  defp handler("changan:items.jinchuang"), do: &__MODULE__.ChanganJinchuang.eat/4
  defp handler("changan:yangjing"), do: &__MODULE__.ChanganYangjing.eat/4
  defp handler("changan:items.yangjing"), do: &__MODULE__.ChanganYangjing.eat/4
  # death zone items (d/death/obj/*.c)
  defp handler("death:tang"), do: &__MODULE__.DeathTang.eat/4
  defp handler("death:hugu"), do: &__MODULE__.DeathHugu.eat/4
  defp handler("death:longdan"), do: &__MODULE__.DeathLongdan.eat/4
  # death/sky zone items (d/death/sky/obj/*.c)
  defp handler("sky:shenjiu"), do: &__MODULE__.SkyShenjiu.eat/4
  defp handler("sky:heshibi"), do: &__MODULE__.SkyHeshibi.eat/4
  defp handler("sky:sheli"), do: &__MODULE__.SkySheli.eat/4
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
                temp:
                  Map.put(
                    character.meta.temp || %{},
                    "last_eat/dan(full)",
                    System.system_time(:second)
                  )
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
                combat: combat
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

  defmodule BaituoFen do
    @moduledoc """
    `d/baituo/obj/fen.c::do_effect`：蛇胆粉（`only_do_effect = 1`）。

    ```c
    if (me->query("eff_qi") >= me->query("max_qi") - 20)
        return notify_fail("你现在气血充盈，不需要用蛇胆粉。\\n");
    if (random(2) == 0) {
        message_vision("$N吃下一包蛇胆粉，觉得象是土豆粉，连呼上当。\\n", me);
        destruct(this_object()); return 1;
    }
    me->add("qi", 30); me->add("eff_qi", 20);
    message_vision("$N吃下一包蛇胆粉，顿觉真气上涌，精神好了些。\\n", me);
    destruct(this_object()); return 1;
    ```

    EX 无 `eff_qi` 字段：LPC `eff_qi` = 伤后气血上限（EX `max_qi`），
    LPC `max_qi` = 未受伤上限（EX `base_qi`，缺失时回落 `max_qi`）。
    故满状态门为 `max_qi >= base_qi - 20`，成功时 qi +30（不超 max_qi）、
    max_qi +20（不超 base_qi）。
    """

    @full "你现在气血充盈，不需要用蛇胆粉。\n"
    @fake_vision "$N吃下一包蛇胆粉，觉得象是土豆粉，连呼上当。\n"
    @heal_vision "$N吃下一包蛇胆粉，顿觉真气上涌，精神好了些。\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %{}
      max_qi = Map.get(vitals, :max_qi, 0) || 0
      base_qi = Map.get(vitals, :base_qi, max_qi) || max_qi

      cond do
        max_qi >= base_qi - 20 ->
          {:done, Helpers.render_to_player(conn, @full)}

        :rand.uniform(2) == 1 ->
          {:done, finish(conn, character, instance, vitals, @fake_vision, false)}

        true ->
          {:done, finish(conn, character, instance, vitals, @heal_vision, true)}
      end
    end

    defp finish(conn, character, instance, vitals, vision, heal?) do
      vitals =
        if heal? do
          max_qi = Map.get(vitals, :max_qi, 0) || 0
          base_qi = Map.get(vitals, :base_qi) || max_qi
          new_max_qi = min(max_qi + 20, base_qi)
          qi = min((Map.get(vitals, :qi, 0) || 0) + 30, new_max_qi)
          %{vitals | max_qi: new_max_qi, qi: qi}
        else
          vitals
        end

      character = %{
        character
        | meta: %{character.meta | vitals: vitals},
          inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
      |> Helpers.render_to_player(String.replace(vision, "$N", "你"))
    end
  end

  defmodule XiyuSanxiaosan do
    @moduledoc """
    `d/xiyu/obj/sanxiaosan.c::do_effect`：三笑逍遥散（播报 + `die_reason` + `die` + 销毁）。
    """

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.PlayerMeta
    alias Kantele.Character.Records
    alias Kantele.Feature.Damage
    alias Kantele.World.RoomActions.Helpers

    @vision "{npc}仰头咽下一包三笑逍遥散。\n"
    @die_reason "服下三笑逍遥散，死的异常幸福"

    def eat(conn, instance, item, character) do
      vision = String.replace(@vision, "三笑逍遥散", Map.get(item, :name) || "三笑逍遥散")

      character = %{
        character
        | meta: PlayerMeta.put_temp(character.meta, "die_reason", @die_reason),
          inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      character =
        case Damage.die(character) do
          {:ok, dead} -> dead
          _ -> character
        end

      Records.save(character)

      {:done,
       conn
       |> put_character(character)
       |> Helpers.broadcast_vision(character.room_id, vision)}
    end
  end

  defmodule XiyuQingxinSan do
    @moduledoc """
    `d/xiyu/obj/xxqingxin-san.c::do_effect`：清心散（播报 + 清 `xx_poison` + 销毁）。
    """

    import Kalevala.Character.Conn, only: [put_character: 2, put_session: 3, get_session: 2]

    alias Kantele.Character.Records
    alias Kantele.World.RoomActions.Helpers

    @vision "{npc}吃下一包清心散。\n"

    def eat(conn, instance, item, character) do
      vision = String.replace(@vision, "清心散", Map.get(item, :name) || "清心散")
      conds = get_session(conn, "conditions") || %{}

      conds =
        if is_map(conds) and (Map.get(conds, "xx_poison") || 0) > 0 do
          Map.delete(conds, "xx_poison")
        else
          conds
        end

      character = %{
        character
        | inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)

      {:done,
       conn
       |> put_character(character)
       |> put_session("conditions", conds)
       |> Helpers.broadcast_vision(character.room_id, vision)}
    end
  end

  defmodule QuanzhenGao do
    @moduledoc """
    `d/quanzhen/npc/obj/gao.c::do_effect`：龟苓膏。

    `pill_drug > 0` 拒服且不销毁；否则 `apply_condition("pill_drug", 2000)`、
    `max_jingli < 1000` 时 `improve_jingli(5 + random(5))`、
    若 `jingli < max_jingli` 则回满，`start_busy(5 + random(5))`，销毁。
    """

    import Kalevala.Character.Conn, only: [put_character: 2, put_session: 3, get_session: 2]

    alias Kantele.Character.{Combat, JingliLimit, Records}
    alias Kantele.World.RoomActions.Helpers

    @drug "pill_drug"
    @blocked "你觉得现在内息未定，经脉隐隐还能感到真气冲荡，不敢贸然服食。\n"
    @vision "{npc}服下一块龟苓膏，急忙开始运功吸收药力。\n"
    @boost "你只觉得精神健旺之极，精力直欲奔腾而出。\n"
    @refresh "你只觉精神饱满之极，全身的疲惫一扫而空。\n"

    def eat(conn, instance, _item, character) do
      conds = get_session(conn, "conditions") || %{}

      if is_map(conds) and (Map.get(conds, @drug) || 0) > 0 do
        {:done, Helpers.render_to_player(conn, @blocked)}
      else
        vitals = character.meta.vitals || %{}
        stats = character.meta.stats || %{}
        max_jingli = Map.get(vitals, :max_jingli, 0) || 0

        {vitals, self_text} =
          if max_jingli < 1000 do
            gain =
              min(
                5 + :rand.uniform(5) - 1,
                max(JingliLimit.current(stats, character) - max_jingli, 0)
              )

            {%{vitals | max_jingli: max_jingli + gain}, @boost}
          else
            {vitals, @refresh}
          end

        vitals =
          if (vitals.jingli || 0) < (vitals.max_jingli || 0) do
            %{vitals | jingli: vitals.max_jingli || 0}
          else
            vitals
          end

        combat = Combat.start_busy(character.meta.combat || %Combat{}, 5 + :rand.uniform(5) - 1)

        character = %{
          character
          | meta: %{character.meta | vitals: vitals, combat: combat},
            inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
        }

        Records.save(character)

        {:done,
         conn
         |> put_character(character)
         |> put_session("conditions", Map.put(conds, @drug, 2000))
         |> Helpers.broadcast_vision(character.room_id, @vision)
         |> Helpers.render_to_player(self_text)}
      end
    end
  end

  defmodule QuanzhenShanshen do
    @moduledoc """
    `d/quanzhen/npc/obj/shanshen.c::do_effect`：老山参。

    LPC `eff_qi > max_qi - 20` → 拒服；否则 `eff_qi + 200`、播报、销毁。
    EX `max_qi` = 伤后气血上限（LPC `eff_qi`），`base_qi` = 未受伤上限（LPC `max_qi`）。
    """

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.Records
    alias Kantele.World.RoomActions.Helpers

    @blocked "你现在没有必要服用这支老山参。\n"
    @vision "{npc}吃下一株老山参，只觉得浑身一股热气兜底冒了上来 !\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %{}
      max_qi = Map.get(vitals, :max_qi, 0) || 0
      base_qi = Map.get(vitals, :base_qi, max_qi) || max_qi

      if max_qi >= base_qi - 20 do
        {:done, Helpers.render_to_player(conn, @blocked)}
      else
        vitals = %{vitals | max_qi: min(max_qi + 200, base_qi)}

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
  end

  defmodule QuanzhenShouwu do
    @moduledoc """
    `d/quanzhen/npc/obj/shouwu.c::do_effect`：何首乌。

    `max_jingli < 100` 时 `improve_jingli(2 + random(1))`（固定 +2），否则无效果；
    销毁物品后 `me->unconcious()`（EX 走 `Damage.unconcious/1`）。
    """

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.{JingliLimit, Records}
    alias Kantele.Feature.Damage
    alias Kantele.World.RoomActions.Helpers

    @boost "你吃下了一支何首乌，只觉得精神健旺之极。\n"
    @noop "你吃下了一支何首乌，但是好象没什么用。\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %{}
      stats = character.meta.stats || %{}
      max_jingli = Map.get(vitals, :max_jingli, 0) || 0

      {vitals, text} =
        if max_jingli < 100 do
          gain = min(2, max(JingliLimit.current(stats, character) - max_jingli, 0))
          {%{vitals | max_jingli: max_jingli + gain}, @boost}
        else
          {vitals, @noop}
        end

      character = %{
        character
        | meta: %{character.meta | vitals: vitals},
          inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      character =
        case Damage.unconcious(character) do
          {:ok, dead} -> dead
          _ -> character
        end

      Records.save(character)

      {:done,
       conn
       |> put_character(character)
       |> Helpers.render_to_player(text)}
    end
  end

  defmodule QuanzhenFuling do
    @moduledoc "`d/quanzhen/obj/fuling.c::do_effect`：茯苓（播报 + 销毁）。"

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.Records
    alias Kantele.World.RoomActions.Helpers

    @text "你三口两口把茯苓吃了下去。\n"

    def eat(conn, instance, _item, character) do
      character = %{
        character
        | inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
      }

      Records.save(character)

      {:done, conn |> put_character(character) |> Helpers.render_to_player(@text)}
    end
  end

  defmodule MingjiaoDahuanDan do
    @moduledoc """
    `d/mingjiao/obj/dahuan-dan.c::do_eat`：大还丹。

    非混元一气功 → `max_neili - 10` + 昏厥；`bonze_drug > 0` → `max_neili - 1`；
    否则 `max_neili + 1`；均置 `bonze_drug = 60` 并销毁。
    """
    import Kalevala.Character.Conn, only: [put_character: 2, put_session: 3, get_session: 2]

    alias Kantele.Character.Records
    alias Kantele.Character.Stats
    alias Kantele.Feature.Damage
    alias Kantele.World.RoomActions.Helpers

    @wrong "吃下一颗大还丹，只觉得肝肠寸断，原来所练内功不符，反而大损真元！\n"
    @over "吃下一颗大还丹，只觉得头重脚轻，摇摇欲倒，原来服食太急太多，药效适得其反！\n"
    @good "吃下一颗大还丹，只觉得体内真力源源滋生，过紫宫，入泥丸 透十二重楼，遍布奇筋八脉，全身功力顿然提高 !\n"

    def eat(conn, instance, _item, character) do
      conds = get_session(conn, "conditions") || %{}
      vitals = character.meta.vitals || %{}
      stats = character.meta.stats || %{}

      if Stats.mapped(stats, "force") != "hunyuan-yiqi" do
        vitals = %{vitals | max_neili: (vitals.max_neili || 0) - 10}
        character = Kantele.World.ItemEats.consume(character, instance, vitals)
        {:ok, character} = Damage.unconcious(character)
        Records.save(character)

        {:done,
         conn
         |> put_character(character)
         |> Helpers.broadcast_vision(character.room_id, @wrong)}
      else
        overdose? = (Map.get(conds, "bonze_drug") || 0) > 0
        delta = if overdose?, do: -1, else: 1
        vitals = %{vitals | max_neili: (vitals.max_neili || 0) + delta}
        character = Kantele.World.ItemEats.consume(character, instance, vitals)
        Records.save(character)

        {:done,
         conn
         |> put_character(character)
         |> put_session("conditions", Map.put(conds, "bonze_drug", 60))
         |> Helpers.broadcast_vision(character.room_id, if(overdose?, do: @over, else: @good))}
      end
    end
  end

  defmodule MingjiaoXiaohuanDan do
    @moduledoc """
    `d/mingjiao/obj/xiaohuan-dan.c::do_effect`：小还丹。

    内力已达 `max_neili * 2` 拒服；非混元一气功 → `neili = 0` + 昏厥；
    `bonze_drug > 0` → `neili - 200`；否则 `neili + 200`；置 `bonze_drug = 30`。
    """
    import Kalevala.Character.Conn, only: [put_character: 2, put_session: 3, get_session: 2]

    alias Kantele.Character.Records
    alias Kantele.Character.Stats
    alias Kantele.Feature.Damage
    alias Kantele.World.RoomActions.Helpers

    @no_need "你现在没必要吃小还丹。\n"
    @wrong "吃下一颗小还丹，只觉得五脏欲裂，原来所练内功不符，反而大损修为！\n"
    @over "吃下一颗小还丹，只觉得头重脚轻，摇摇欲倒，原来服食太急太多，药效适得其反！\n"
    @good "吃下一颗小还丹，只觉得身轻如燕，四肢百骸真气充盈无比，几欲奔腾而出！\n"

    def eat(conn, instance, _item, character) do
      conds = get_session(conn, "conditions") || %{}
      vitals = character.meta.vitals || %{}
      stats = character.meta.stats || %{}
      neili = vitals.neili || 0
      max_neili = vitals.max_neili || 0

      cond do
        neili >= max_neili * 2 ->
          {:done, Helpers.render_to_player(conn, @no_need)}

        Stats.mapped(stats, "force") != "hunyuan-yiqi" ->
          character = Kantele.World.ItemEats.consume(character, instance, %{vitals | neili: 0})
          {:ok, character} = Damage.unconcious(character)
          Records.save(character)

          {:done,
           conn
           |> put_character(character)
           |> Helpers.broadcast_vision(character.room_id, @wrong)}

        true ->
          overdose? = (Map.get(conds, "bonze_drug") || 0) > 0
          delta = if overdose?, do: -200, else: 200

          character =
            Kantele.World.ItemEats.consume(character, instance, %{vitals | neili: neili + delta})

          Records.save(character)

          {:done,
           conn
           |> put_character(character)
           |> put_session("conditions", Map.put(conds, "bonze_drug", 30))
           |> Helpers.broadcast_vision(character.room_id, if(overdose?, do: @over, else: @good))}
      end
    end
  end

  defmodule MingjiaoJinchuangYao do
    @moduledoc """
    `d/mingjiao/obj/jinchuang-yao.c::do_eat`：金创药。

    满血拒服；`bonze_drug > 0` → `qi - 50`；否则 `receive_curing("qi", 50)`；
    置 `bonze_drug = 15` 并销毁。
    """
    import Kalevala.Character.Conn, only: [put_character: 2, put_session: 3, get_session: 2]

    alias Kantele.Character.{Records, Vitals}
    alias Kantele.World.RoomActions.Helpers

    @no_need "你现在不需要用金创药。\n"
    @over "吃下一包金创药，只觉胸口烦恶欲呕，四肢乏力，原来服食太急太多，药效适得其反！\n"
    @good "吃下一包金创药，只觉精神振作，气色看起来好多了。\n"

    def eat(conn, instance, _item, character) do
      conds = get_session(conn, "conditions") || %{}
      vitals = character.meta.vitals || %{}
      qi = vitals.qi || 0
      max_qi = vitals.max_qi || 0

      if qi == max_qi do
        {:done, Helpers.render_to_player(conn, @no_need)}
      else
        overdose? = (Map.get(conds, "bonze_drug") || 0) > 0
        vitals = if overdose?, do: %{vitals | qi: qi - 50}, else: Vitals.curing(vitals, :qi, 50)
        character = Kantele.World.ItemEats.consume(character, instance, vitals)
        Records.save(character)

        {:done,
         conn
         |> put_character(character)
         |> put_session("conditions", Map.put(conds, "bonze_drug", 15))
         |> Helpers.broadcast_vision(character.room_id, if(overdose?, do: @over, else: @good))}
      end
    end
  end

  defmodule XiakedaoCao do
    @moduledoc """
    `d/xiakedao/obj/cao.c::do_effect`：腐心草（吃下一株肚子疼，销毁）。

        message_vision(HIG "$N" HIG "吃下一株腐心草，顿"
                       "然间有点肚子疼...赶紧去厕所！\\n" NOR, this_player());
        destruct(this_object());
    """
    alias Kantele.Character.Records
    alias Kantele.World.RoomActions.Helpers

    @vision "$N吃下一株腐心草，顿然间有点肚子疼...赶紧去厕所！\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %{}
      character = Kantele.World.ItemEats.consume(character, instance, vitals)
      Records.save(character)

      {:done,
       conn
       |> put_character(character)
       |> Helpers.broadcast_vision(character.room_id, @vision)}
    end
  end

  defmodule XiakedaoZhou do
    @moduledoc """
    `d/xiakedao/obj/zhou.c::do_effect`：腊八粥（补内力，销毁）。

    LPC：

        neili = me->query("max_neili");
        neili_limit = me->query_neili_limit();
        if (neili < neili_limit) {
                neili += random(50) + 1;
                if (neili >= neili_limit) neili = neili_limit;
                me->add("neili", 25 - random(50));
                message_vision("...顿然间只觉一股热气直沁心肺...\\n", me);
        } else
                message_vision("...不怎么甜，有点苦...\\n", me);
        destruct(this_object());

    `query_neili_limit()` → `Kantele.Character.NeiliLimit.current/2`；
    `neili += random(50)+1` 的局部值只用于条件与封顶展示，实际落到角色的只有
    `add("neili", 25 - random(50))`（-24..25，下限 0）。
    """
    alias Kantele.Character.{NeiliLimit, Records, Stats}
    alias Kantele.World.RoomActions.Helpers

    @good "$N吃下一碗腊八粥，顿然间只觉一股热气直沁心肺...\n"
    @bitter "$N吃下一碗腊八粥，不怎么甜，有点苦...\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %{}
      stats = character.meta.stats || %Stats{}
      neili_limit = NeiliLimit.current(stats, character)
      can_gain? = (vitals.max_neili || 0) < neili_limit

      vitals =
        if can_gain? do
          delta = 25 - (:rand.uniform(50) - 1)
          %{vitals | neili: max((vitals.neili || 0) + delta, 0)}
        else
          vitals
        end

      vision = if can_gain?, do: @good, else: @bitter
      character = Kantele.World.ItemEats.consume(character, instance, vitals)
      Records.save(character)

      {:done,
       conn
       |> put_character(character)
       |> Helpers.broadcast_vision(character.room_id, vision)}
    end
  end

  def consume(character, instance, vitals) do
    %{
      character
      | meta: %{character.meta | vitals: vitals},
        inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
    }
  end

  defmodule ChanganJinchuang do
    @moduledoc """
    `d/changan/npc/obj/jinchuang.c::do_effect`：金创药。

    满气血拒服；否则 `receive_curing("qi", 50)` 并销毁。
    """

    alias Kantele.Character.{Records, Vitals}
    alias Kantele.World.RoomActions.Helpers

    @no_need "你现在不需要用金创药。\n"
    @vision "$N吃下一包金创药，气色看起来好多了。\n"

    def eat(conn, instance, _item, character) do
      vitals = character.meta.vitals || %Vitals{}

      if (vitals.qi || 0) >= (vitals.max_qi || 0) do
        {:done, Helpers.render_to_player(conn, @no_need)}
      else
        vitals = Vitals.heal(vitals, :qi, 50)
        character = Kantele.World.ItemEats.consume(character, instance, vitals)
        Records.save(character)

        {:done,
         conn
         |> put_character(character)
         |> Helpers.broadcast_vision(character.room_id, @vision)}
      end
    end
  end

  defmodule ChanganYangjing do
    @moduledoc """
    `d/changan/npc/obj/yangjing.c::do_effect`：养精丹。

    播报「$N吃下一粒养精丹。」，`receive_curing("jing", max_jing / 50)` 并销毁。
    """

    alias Kantele.Character.{Records, Vitals}
    alias Kantele.World.RoomActions.Helpers

    @vision "$N吃下一粒养精丹。\n"

    def eat(conn, instance, item, character) do
      vitals = character.meta.vitals || %Vitals{}
      amount = div(vitals.max_jing || 0, 50)
      vitals = Vitals.heal(vitals, :jing, amount)
      character = Kantele.World.ItemEats.consume(character, instance, vitals)
      Records.save(character)

      {:done,
       conn
       |> put_character(character)
       |> Helpers.broadcast_vision(character.room_id, @vision)}
    end
  end

  # ---- death zone items (d/death/obj/*.c) ----

  defmodule DeathTang do
    @moduledoc """
    `d/death/obj/tang.c::do_eat`：孟婆汤（忙门检查 + 全满 + 清除状态 + 疲劳1秒 + 销毁）。

    LPC：
      if (me->is_busy()) return notify_fail("急什么，小心别噎着了。\n");
      message_vision("$N一仰头，将孟婆汤全部喝了下去，精神为之一振。\n");
      set qi/jing/jingli/neili/eff_qi/eff_jing 到 max;
      food/water 到 max; clear_condition();
      start_busy(1);
      destruct(this_object());
    """

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.{Combat, Records, Vitals}
    alias Kantele.Character.ConditionEvent
    alias Kantele.Feature.Damage
    alias Kantele.World.RoomActions.Helpers

    @busy "急什么，小心别噎着了。\n"
    @vision "$N一仰头，将孟婆汤全部喝了下去，精神为之一振。\n"

    def eat(conn, instance, _item, character) do
      cond do
        Combat.busy?(character.meta.combat) ->
          {:done, Helpers.render_to_player(conn, @busy)}

        true ->
          vitals = %{
            (character.meta.vitals || %Vitals{})
            | qi: character.meta.vitals.max_qi || 0,
              jing: character.meta.vitals.max_jing || 0,
              jingli: character.meta.vitals.max_jingli || 0,
              neili: character.meta.vitals.max_neili || 0,
              food: Damage.max_food_capacity(character),
              water: Damage.max_water_capacity(character)
          }

          combat = Combat.start_busy(character.meta.combat || %Combat{}, 1)

          character = %{
            character
            | meta: %{
                character.meta
                | vitals: vitals,
                  combat: combat
              }
          }

          # LPC clear_condition()
          conn = ConditionEvent.clear_all(conn)

          character = Kantele.World.ItemEats.consume(character, instance, vitals)
          Records.save(character)

          {:done,
           conn
           |> put_character(character)
           |> Helpers.broadcast_vision(character.room_id, @vision)}
      end
    end
  end

  defmodule DeathHugu do
    @moduledoc """
    `d/death/obj/hugu.c::do_effect`：虎骨（全满 + force +2亿 + 疲劳6秒 + 销毁）。
    """

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.{Combat, LearnGate, Records, Stats, Vitals}
    alias Kantele.World.RoomActions.Helpers

    @busy "急什么，小心别噎着了。\n"
    @vision "$N将虎骨嚼烂吞下，只感一股真气直冲顶门。\n"

    def eat(conn, instance, _item, character) do
      cond do
        Combat.busy?(character.meta.combat) ->
          {:done, Helpers.render_to_player(conn, @busy)}

        true ->
          vitals = %{
            (character.meta.vitals || %Vitals{})
            | qi: character.meta.vitals.max_qi || 0,
              jing: character.meta.vitals.max_jing || 0,
              jingli: character.meta.vitals.max_jingli || 0,
              neili: character.meta.vitals.max_neili || 0
          }

          stats = character.meta.stats || %Stats{}
          {stats, _} = LearnGate.improve_skill(stats, "force")
          combat = Combat.start_busy(character.meta.combat || %Combat{}, 6)

          character = %{
            character
            | meta: %{
                character.meta
                | vitals: vitals,
                  stats: stats,
                  combat: combat
              }
          }

          character = Kantele.World.ItemEats.consume(character, instance, vitals)
          Records.save(character)

          {:done,
           conn
           |> put_character(character)
           |> Helpers.broadcast_vision(character.room_id, @vision)}
      end
    end
  end

  defmodule DeathLongdan do
    @moduledoc """
    `d/death/obj/longdan.c::do_effect`：龙胆（全满 + force +2亿 + 疲劳6秒 + 销毁）。
    """

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.{Combat, LearnGate, Records, Stats, Vitals}
    alias Kantele.World.RoomActions.Helpers

    @busy "急什么，小心别噎着了。\n"
    @vision "$N生吞下一只血淋淋的龙胆，只感一股真气从体内澎湃而出。\n"

    def eat(conn, instance, _item, character) do
      cond do
        Combat.busy?(character.meta.combat) ->
          {:done, Helpers.render_to_player(conn, @busy)}

        true ->
          vitals = %{
            (character.meta.vitals || %Vitals{})
            | qi: character.meta.vitals.max_qi || 0,
              jing: character.meta.vitals.max_jing || 0,
              jingli: character.meta.vitals.max_jingli || 0,
              neili: character.meta.vitals.max_neili || 0
          }

          stats = character.meta.stats || %Stats{}
          {stats, _} = LearnGate.improve_skill(stats, "force")
          combat = Combat.start_busy(character.meta.combat || %Combat{}, 6)

          character = %{
            character
            | meta: %{
                character.meta
                | vitals: vitals,
                  stats: stats,
                  combat: combat
              }
          }

          character = Kantele.World.ItemEats.consume(character, instance, vitals)
          Records.save(character)

          {:done,
           conn
           |> put_character(character)
           |> Helpers.broadcast_vision(character.room_id, @vision)}
      end
    end
  end

  # ---- death/sky zone items (d/death/sky/obj/*.c) ----
  # shenjiu：drink 命令由 ItemDrinks.SkyShenjiu 处理；heshibi/sheli：xi 命令由
  # ItemActionHandlers.SkyXi 处理。下方 eat/4 仅作兜底，返回 :fallback 让通用
  # eat 命令按原样处理（LPC 中两物均不响应 "eat" 动词）。

  defmodule SkyShenjiu do
    @moduledoc "`d/sky/obj/shenjiu.c::do_eat`：天乙神酒（由饮用命令 ItemDrinks.SkyShenjiu 处理）。"

    def eat(_conn, _instance, _item, _character), do: :fallback
  end

  defmodule SkyHeshibi do
    @moduledoc "`d/sky/obj/heshibi.c::do_eat`：何氏壁（由 ItemActionHandlers.SkyXi 处理 xi 动词）。"

    def eat(_conn, _instance, _item, _character), do: :fallback
  end

  defmodule SkySheli do
    @moduledoc "`d/sky/obj/sheli.c::do_eat`：魔尊舍利（由 ItemActionHandlers.SkyXi 处理 xi 动词）。"

    def eat(_conn, _instance, _item, _character), do: :fallback
  end

  # #71 北京：养精丹系列 / 小还丹系列（only_do_effect = 1，数据在 beijing.ucl meta.medicine/effect）
  defp handler("beijing:danA_1"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danA_1"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danA_2"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danA_2"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danA_3"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danA_3"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danA_4"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danA_4"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danA_5"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danA_5"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danB_1"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danB_1"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danB_2"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danB_2"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danB_3"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danB_3"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danB_4"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danB_4"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danB_5"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danB_5"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:danB_6"), do: &__MODULE__.BeijingDan.eat/4
  defp handler("beijing:items.danB_6"), do: &__MODULE__.BeijingDan.eat/4

  defmodule BeijingDan do
    @moduledoc """
    `d/beijing/npc/dan/danA_*.c` / `danB_*.c::do_effect`（北京养精丹/小还丹系列）。

    数据全在 `data/world/beijing.ucl` 的 `meta.medicine` / `meta.effect`：
      - `medicine = %{jing => 100}` 或 `%{qi => 300}` 等：回复对应当前值（封顶 max_*）
      - `effect.cooldown`：秒数冷却，存入 `temp[cooldown_key]`
      - `effect.full_vital`：判定该当前值是否已达 max_*，达则拒服
      - `effect.full_text`：拒服私有文案
      - `effect.vision_text`：房间广播（{npc} 占位）
      - `effect.busy`：忙门秒数
    """

    import Kalevala.Character.Conn, only: [put_character: 2]

    alias Kantele.Character.Combat
    alias Kantele.Character.Records
    alias Kantele.Character.Vitals
    alias Kantele.World.RoomActions.Helpers

    def eat(conn, instance, item, character) do
      meta = Map.get(item, :meta, %{})
      medicine = Map.get(meta, :medicine, %{})
      effect = Map.get(meta, :effect, %{})

      cooldown_key = Map.get(effect, :cooldown_key)
      cooldown = Map.get(effect, :cooldown, 0)
      full_vital = Map.get(effect, :full_vital)
      full_text = Map.get(effect, :full_text)
      vision_text = Map.get(effect, :vision_text, "")
      busy = Map.get(effect, :busy, 0)

      vitals = character.meta.vitals || %Vitals{}
      temp = Map.get(character.meta, :temp) || %{}

      cond do
        # 冷却未到
        is_binary(cooldown_key) and cooldown > 0 and
          (Map.get(temp, cooldown_key) or 0) > 0 and
            System.system_time(:second) - (Map.get(temp, cooldown_key) or 0) < cooldown ->
          {:done, Helpers.render_to_player(conn, "你刚服用过药，需药性发挥完效用以后才能继续服用。\n")}

        # 当前值已满，无需服用
        is_binary(full_vital) and
            Map.get(vitals, full_vital, 0) >= (Map.get(vitals, :"max_#{full_vital}", 0) or 0) ->
          {:done, Helpers.render_to_player(conn, "#{full_text}\n")}

        true ->
          vital_key = Keyword.keys(medicine) |> hd()
          amount = Map.get(medicine, vital_key, 0)
          new_vitals = Vitals.heal(vitals, vital_key, amount)

          new_temp = Map.put(temp, cooldown_key or "last_eat/dan", System.system_time(:second))
          combat = Combat.start_busy(character.meta.combat || %Combat{}, busy)

          character = %{
            character
            | meta: %{
                character.meta
                | vitals: new_vitals,
                  combat: combat,
                  temp: new_temp
              },
              inventory: Enum.reject(List.wrap(character.inventory), &(&1.id == instance.id))
          }

          Records.save(character)

          vision = String.replace(vision_text, "{npc}", Map.get(item, :name) or "某人")
          self_text = String.replace(vision, "{npc}", "你")

          {:done,
           conn
           |> put_character(character)
           |> Helpers.broadcast_vision(character.room_id, vision, exclude_actor: true)
           |> Helpers.render_to_player(self_text)}
      end
    end
  end
end
