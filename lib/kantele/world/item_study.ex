defmodule Kantele.World.ItemStudy do
  @moduledoc """
  逐物品自定义 `study` 行为（LPC `init()` 里 `add_action("do_study", "study")` 的忠实移植）。

  大多数秘籍走通用流程（物品 `meta.book` + `StudyCommand`），但少数物品在
  `init()` 里挂了**自己的** `do_study`，语义与通用流程不同（门槛、消耗、文案都不同），
  必须按物品 id 派发：

  - `kunlun:items.lyj_book`（`d/kunlun/obj/lyj-book.c`）：正两仪剑心得，只对
    100 < 两仪剑法 <= 180 的玩家有效，扣 40 精。
  - `lingxiao:items.book_iron`（`d/lingxiao/obj/book-iron.c`）：铁手掌，
    **必须在战斗中**且 30 <= 招架 <= 100 才有效，扣 20 精。

  `study/4` 返回 `{:done, conn}`（已处理，命令结束）或 `:fallback`（交回通用流程）。

  ## 与 LPC 的差异

  LPC `improve_skill(skill, amount, 1)` 走「learned 点数累积到 (lvl+1)^2 才升级」的曲线，
  本项目 `Kantele.Character.Stats.improve_skill/2` 统一简化为「等级 +1」（全库秘籍同款，
  见 `StudyCommand.execute_study/4`）。此处沿用同一简化，不单为两本书另造一套曲线。
  """

  alias Kantele.Character.CommandView
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn

  @doc "按物品定义 id 派发自定义研读；无自定义行为返回 `:fallback`。"
  def study(conn, book_instance, arg, character) do
    # 派发键是**物品定义** id（实例 id 形如 "inst-..."，且书册可能挂随机标题副本）
    item = Kantele.World.Item.instance_item(book_instance)

    case handler(Map.get(item, :id)) do
      nil -> :fallback
      fun -> fun.(conn, arg, character)
    end
  end

  defp handler("kunlun:lyj_book"), do: &__MODULE__.LiangyiXinde.study/3
  defp handler("kunlun:items.lyj_book"), do: &__MODULE__.LiangyiXinde.study/3
  defp handler("lingxiao:items.book_iron"), do: &__MODULE__.IronHand.study/3
  defp handler(_), do: nil

  @doc """
  `read` 动词的逐物品自定义实现（LPC `add_action("do_du", "read")`）。

  与 `study/4` 分开是因为 `read <技能> from <书>` 的 `arg` 是**整段**
  （含 "from <书名>"），而 `study` 的 arg 只有书名。返回 `{:done, conn}` 或
  `:fallback`（交回通用 `read_text` 流程）。
  """
  def read(conn, instance, item, arg) do
    case read_handler(Map.get(item, :id)) do
      nil -> :fallback
      fun -> fun.(conn, instance, arg, current(conn))
    end
  end

  defp read_handler("clone_lib:liumai_shenjian"),
    do: &__MODULE__.LiumaiJianpu.read/4

  defp read_handler("clone_lib:tianshu1"),
    do: &__MODULE__.WangqingTianshu.read/4

  defp read_handler(_), do: nil

  # 当前生效的 character（与其它 handler 一致：优先读 private.update_character）
  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  defmodule LiumaiJianpu do
    @moduledoc """
    `clone/lonely/book/liumai-shenjian.c` 的 `do_du`（read）：六脉神剑谱。

    三个绝招（无形剑气 / 六脉剑气 / 万剑纵横）+ 六路子剑法基础研读。
    `destruct(this_object())` 等价为把该书实例从背包移除（单件秘籍读一次即毁）。

    ## 与 LPC 的差异

    - LPC `improve_skill(skill, 1500000)` 的 150 万学习点按项目统一约定
      （`Kantele.Character.Stats.improve_skill/2`）折算为「等级 +1」。
    - `can_perform/...` 习得标记写入 `meta.env`（LPC `set()` 属性仓库），
      供后续绝招判定消费。
    """

    alias Kantele.Character.CommandView
    alias Kantele.Character.Combat
    alias Kantele.Character.Records
    alias Kantele.Character.Stats
    alias Kantele.World.Item
    alias Kantele.World.RoomActions.Helpers

    import Kalevala.Character.Conn

    @perform_skills ["无形剑气", "六脉剑气", "万剑纵横"]
    @sword_aliases %{
      "shaochong-sword" => "shaochong-sword",
      "少冲剑" => "shaochong-sword",
      "guanchong-sword" => "guanchong-sword",
      "关冲剑" => "guanchong-sword",
      "shaoze-sword" => "shaoze-sword",
      "少泽剑" => "shaoze-sword",
      "zhongchong-sword" => "zhongchong-sword",
      "中冲剑" => "zhongchong-sword",
      "shangyang-sword" => "shangyang-sword",
      "商阳剑" => "shangyang-sword",
      "shangyang" => "shangyang-sword",
      "shaoshang-sword" => "shaoshang-sword",
      "少商剑" => "shaoshang-sword"
    }

    def read(conn, instance, arg, character) do
      {skill, book} = parse_arg(arg)

      cond do
        is_nil(skill) ->
          fail(conn, "研读六脉神剑谱指令格式：read <技能> from <六脉神剑谱>\n")

        Combat.busy?(character.meta.combat) ->
          fail(conn, "你现在正忙着呢。\n")

        Combat.fighting?(character.meta.combat) ->
          fail(conn, "你无法在战斗中专心下来研读新知！\n")

        no_fight_room?(character.room_id) and env_get(character, "doing") != "scheme" ->
          fail(conn, "你无法在这里静下心来研读六脉神剑谱。\n")

        Stats.skill(character.meta.stats, "literate") <= 0 ->
          fail(conn, "你是个文盲，先学点文化(literate)吧。\n")

        not Item.matches?(instance_item(instance), book) ->
          fail(conn, "这里没有这本书。\n")

        skill not in @perform_skills and not Map.has_key?(@sword_aliases, skill) ->
          fail(conn, "六脉神剑谱上并没有记载你打算研究的内容。\n")

        (character.meta.stats.combat_exp || 0) < 1_000_000 ->
          fail(conn, "你的实战经验不足，再怎么读也没用。\n")

        character.meta.vitals.jing < 100 or character.meta.vitals.qi < 100 or
            character.meta.vitals.neili < 200 ->
          fail(conn, "你现在过于疲倦，无法专心下来研读新知。\n")

        skill == "无形剑气" ->
          read_perform(
            conn,
            instance,
            character,
            "qi",
            "liumai-shenjian",
            185,
            10,
            "无形剑气",
            "你六脉神剑不够熟练，无法研读此绝招！\n"
          )

        skill == "六脉剑气" ->
          read_perform(
            conn,
            instance,
            character,
            "six",
            "liumai-shenjian",
            220,
            18,
            "六脉剑气",
            "你六脉神剑不够熟练，无法研读此绝招！\n"
          )

        skill == "万剑纵横" ->
          read_zong(conn, instance, character)

        Stats.skill(character.meta.stats, "liumai-shenjian") > 0 ->
          fail(conn, "你不是已经会六脉神剑了吗？还学这干什么？\n")

        true ->
          read_sword(conn, instance, character, Map.fetch!(@sword_aliases, skill))
      end
    end

    # ---- 三个绝招 ----

    defp read_perform(conn, instance, character, mark, skill_id, min_level, dice, name, low_msg) do
      cond do
        env_get(character, "can_perform/#{skill_id}/#{mark}") ->
          fail(conn, "你不是已经会了吗？\n")

        Stats.skill(character.meta.stats, skill_id) < min_level ->
          fail(conn, low_msg)

        :rand.uniform(dice) != 1 ->
          character = damage_vitals(character, 1, 15)
          save_and_put(conn, character, "你研究了半天，仍然无法将「#{name}」融会贯通！\n")

        true ->
          perform_success(conn, instance, character, skill_id, mark, name)
      end
    end

    defp read_zong(conn, instance, character) do
      cond do
        env_get(character, "can_perform/liumai-shenjian/zong") ->
          fail(conn, "你不是已经会了吗？\n")

        Stats.skill(character.meta.stats, "liumai-shenjian") < 240 ->
          fail(conn, "你六脉神剑不够熟练，无法研读此绝招！\n")

        Stats.skill(character.meta.stats, "force") < 340 ->
          fail(conn, "你内功火候不够，无法研读此绝招！\n")

        :rand.uniform(50) != 1 ->
          character = damage_vitals(character, 1, 15)
          save_and_put(conn, character, "你研究了半天，仍然无法将「万剑纵横」融会贯通！\n")

        true ->
          perform_success(conn, instance, character, "liumai-shenjian", "zong", "万剑纵横")
      end
    end

    defp perform_success(conn, instance, character, skill_id, mark, name) do
      stats =
        character.meta.stats
        |> improve("finger")
        |> improve(skill_id)
        |> improve("martial-cognize")

      character =
        character
        |> Map.put(:meta, %{character.meta | stats: stats})
        |> env_put("can_perform/#{skill_id}/#{mark}", 1)
        |> remove_book(instance)

      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(
        character.room_id,
        "$N翻看剑谱，仔细研究上面所记载的武学，霎那间忽有所悟……\n$N长叹一声，感慨万千，将内力收回丹田。"
      )
      |> render(CommandView, "text", %{text: "你学会了「#{name}」。\n"})
      |> prompt(CommandView, "prompt", %{})
      |> then(&{:done, &1})
    end

    # ---- 六路子剑法基础研读 ----

    defp read_sword(conn, instance, character, skill) do
      stats = character.meta.stats
      lv = Stats.skill(stats, skill)

      cond do
        lv >= 1 ->
          fail(conn, "你研读了一会儿，但是发现上面所说的实在有限。\n")

        true ->
          stats = improve(stats, skill)

          character = %{character | meta: %{character.meta | stats: stats}}
          character = damage_vitals(character, :rand.uniform(50) + 30, :rand.uniform(50) + 30)
          character = remove_book(character, instance)
          Records.save(character)

          conn
          |> put_character(character)
          |> Helpers.broadcast_vision(
            character.room_id,
            "#{character.name}正专心地研读六脉神剑谱。",
            exclude_actor: true
          )
          |> render(CommandView, "text", %{text: "你仔细研读六脉神剑谱，颇有心得。\n"})
          |> prompt(CommandView, "prompt", %{})
          |> then(&{:done, &1})
      end
    end

    # ---- helpers ----

    defp parse_arg(arg) when is_binary(arg) do
      case Regex.run(~r/^\s*(\S+)\s+from\s+(.+?)\s*$/, arg) do
        [_, skill, book] -> {skill, book}
        _ -> {nil, nil}
      end
    end

    defp parse_arg(_), do: {nil, nil}

    defp improve(stats, skill) do
      {stats, _} = Kantele.Character.SkillUpgrade.improve(stats, skill)
      stats
    end

    defp damage_vitals(character, qi_loss, jing_loss) do
      vitals = character.meta.vitals

      vitals = %{
        vitals
        | qi: max(vitals.qi - qi_loss, 1),
          jing: max(vitals.jing - jing_loss, 1)
      }

      %{character | meta: %{character.meta | vitals: vitals}}
    end

    defp remove_book(character, instance) do
      inventory = Enum.reject(character.inventory || [], fn inst -> inst.id == instance.id end)

      %{character | inventory: inventory}
    end

    defp env_get(character, key) do
      Map.get(character.meta.env || %{}, key)
    end

    defp env_put(character, key, value) do
      env = Map.put(character.meta.env || %{}, key, value)
      %{character | meta: %{character.meta | env: env}}
    end

    defp instance_item(instance), do: Item.instance_item(instance)

    defp no_fight_room?(room_id) when is_binary(room_id) do
      case :global.whereis_name({Kalevala.World.Room, room_id}) do
        pid when is_pid(pid) ->
          case Map.get(:sys.get_state(pid), :data) do
            %{} = data -> Kantele.World.Room.has_flag?(data, "no_fight")
            _ -> false
          end

        _ ->
          false
      end
    end

    defp no_fight_room?(_), do: false

    # LPC 掉线/忙时的「研究了半天」分支：start_busy(15) + set("jing", 1)
    defp save_and_put(conn, character, text) do
      character = %{
        character
        | meta: %{character.meta | vitals: %{character.meta.vitals | jing: 1}}
      }

      Records.save(character)

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
      |> then(&{:done, &1})
    end

    defp fail(conn, text) do
      {:done,
       conn
       |> render(CommandView, "text", %{text: text})
       |> prompt(CommandView, "prompt", %{})}
    end
  end

  defmodule LiangyiXinde do
    @moduledoc "`d/kunlun/obj/lyj-book.c` `do_study`：正两仪剑心得。"
    @skills ~w(shu book xinde)

    def study(conn, arg, character) do
      skill = Stats.skill(character.meta.stats, "liangyi-jian")

      cond do
        String.trim(arg) not in @skills ->
          fail(conn, "你要学什么？\n")

        character.meta.vitals.jing < 30 ->
          fail(conn, "你太累了，还是歇会再研究吧！\n")

        skill > 100 and skill <= 180 ->
          do_study(conn, character)

        true ->
          # LPC 两条分支都 return 1（无提示、无消耗），命令静默结束
          {:done, conn}
      end
    end

    defp do_study(conn, character) do
      stats = character.meta.stats
      vitals = %{character.meta.vitals | jing: character.meta.vitals.jing - 40}

      gain = div(stats.int, 2) + div(Stats.skill(stats, "literate"), 5)
      stats = apply_gain(stats, gain)

      character = %{character | meta: %{character.meta | stats: stats, vitals: vitals}}
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(character.room_id, "$N苦心研究「两仪剑心得」，思索良久，似乎有所领悟。")
      |> finish()
    end

    # 简化模型：每次研读升 1 级（与 StudyCommand 一致）
    defp apply_gain(stats, _gain) do
      {stats, _} = Kantele.Character.SkillUpgrade.improve(stats, "liangyi-jian")
      stats
    end

    defp fail(conn, text) do
      {:done,
       conn
       |> render(CommandView, "text", %{text: text})
       |> prompt(CommandView, "prompt", %{})}
    end

    defp finish(conn) do
      {:done, prompt(conn, CommandView, "prompt", %{})}
    end
  end

  defmodule IronHand do
    @moduledoc """
    `d/lingxiao/obj/book-iron.c` `do_study`：铁手掌（易筋经攻防篇）。
    **只在战斗中**生效 —— 所以 `StudyCommand` 的「战斗中不能研读」守卫对本书不适用。
    """
    @skills ["iron hand", "hand"]

    def study(conn, arg, character) do
      skill = Stats.skill(character.meta.stats, "parry")

      cond do
        String.trim(arg) not in @skills ->
          fail(conn, "你要学什么？\n")

        fighting?(character) and skill >= 30 and skill <= 100 ->
          do_study(conn, character)

        true ->
          # LPC `return 0` = 未处理，落到全局 study —— 而全局 study 在战斗中会被拒绝，
          # 净效果就是「没反应」。这里直接静默结束。
          {:done, conn}
      end
    end

    defp do_study(conn, character) do
      stats = character.meta.stats
      vitals = %{character.meta.vitals | jing: character.meta.vitals.jing - 20}
      stats = apply_gain(stats, stats.int)

      character = %{character | meta: %{character.meta | stats: stats, vitals: vitals}}
      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(
        character.room_id,
        "$N一边战斗，一边抽空急急忙忙地拿出铁手掌仔细研究。"
      )
      |> prompt(CommandView, "prompt", %{})
      |> then(&{:done, &1})
    end

    defp apply_gain(stats, _gain) do
      {stats, _} = Kantele.Character.SkillUpgrade.improve(stats, "parry")
      stats
    end

    defp fighting?(character) do
      Kantele.Character.Combat.fighting?(character.meta.combat)
    end

    defp fail(conn, text) do
      {:done,
       conn
       |> render(CommandView, "text", %{text: text})
       |> prompt(CommandView, "prompt", %{})}
    end
  end

  defmodule WangqingTianshu do
    @moduledoc """
    `clone/fam/max/tianshu1.c` 的 `do_read`（read）：忘情天书。

    读书获得一次死亡保护（`skybook/guard/death +1`）。前置：
    - 非忙、非战斗；
    - `skybook/guard/death < 1` 且 `combat_exp <= 50000000`（否则强光刺眼读不了）。

    读后 `start_busy(10)` 并销毁该书（单件）。

    对应 LPC：

        void init() { add_action("do_read", "read"); }
        int do_read(string arg) { ... me->add("skybook/guard/death", 1);
                                  me->start_busy(10); destruct(this_object()); }
    """

    alias Kantele.Character.Combat
    alias Kantele.Character.CommandView
    alias Kantele.Character.DeathPenalty
    alias Kantele.Character.Records
    alias Kantele.World.Item
    alias Kantele.World.RoomActions.Helpers

    import Kalevala.Character.Conn

    def read(conn, instance, arg, character) do
      item = Item.instance_item(instance)

      cond do
        # LPC 顺序：先忙/战斗，再判 arg 是否指本书（`arg && id(arg)`）
        Combat.busy?(character.meta.combat) ->
          fail(conn, "你现在正忙着呢。\n")

        Combat.fighting?(character.meta.combat) ->
          fail(conn, "战斗中无法研读。\n")

        arg == "" or not Item.matches?(item, arg) ->
          :fallback

        DeathPenalty.protection_count(character) >= 1 or
            (character.meta.stats.combat_exp || 0) > 50_000_000 ->
          fail(conn, "\n你轻轻翻开书页，突然间一道强光射来，什么都看不清楚。\n")

        true ->
          do_read(conn, instance, item, character)
      end
    end

    defp do_read(conn, instance, item, character) do
      character =
        character
        |> grant_protection()
        |> put_combat(Combat.start_busy(character.meta.combat, 10))
        |> remove_book(instance)

      Records.save(character)

      conn
      |> put_character(character)
      |> Helpers.broadcast_vision(
        character.room_id,
        "$N轻轻翻开#{item.name}书页，霎时间一道光华闪过$P的面庞。"
      )
      |> render(CommandView, "text", %{text: "冥冥中你似乎受到了某种的启迪，往日的一切烦恼渐渐消逝殆尽。\n"})
      |> prompt(CommandView, "prompt", %{})
      |> then(&{:done, &1})
    end

    defp grant_protection(character) do
      DeathPenalty.put_protection(character, DeathPenalty.protection_count(character) + 1)
    end

    defp put_combat(character, combat),
      do: %{character | meta: %{character.meta | combat: combat}}

    defp remove_book(character, instance) do
      inventory = Enum.reject(character.inventory || [], fn inst -> inst.id == instance.id end)

      %{character | inventory: inventory}
    end

    defp fail(conn, text) do
      {:done,
       conn
       |> render(CommandView, "text", %{text: text})
       |> prompt(CommandView, "prompt", %{})}
    end
  end
end
