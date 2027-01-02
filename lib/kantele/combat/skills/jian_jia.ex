defmodule Kantele.Combat.Skills.JianJia do
  @moduledoc """
  武学实装「jian-jia」（源 jian-jia.c，由 translate_skill.exs 生成）

  核对说明：
  - 动态招式 0 式（值含 this_player/query_skill/random，
    需在拿到出招属性后用公式复现，参照 lib/kantele/combat/skills/huashan_jian.ex）。
  - 源码钩子/条件：practice_skill
  - perform/exert 路由骨架见 tmp/perf_out/jian_jia/
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats
  alias Kantele.Character.PlayerMeta
  alias Kantele.Combat.Broadcast
  alias Kantele.World.Room

  import Kalevala.Character.Conn, only: [put_character: 2]

  @actions []

  @impl true
  def id(), do: "jian-jia"

  @impl true
  def valid_enable(usage), do: usage in ["tanqin-jifa"]

  @impl true
  def practice_cost(), do: %{qi: 10, neili: 0}

  # LPC 另有一道门：`me->query_temp("handing")` 必须是 `valid_as_qin()` 的琴，
  # practice_check/1 仅持 character 快照、拿不到手持物件对象，故只建模 jing/qi。
  @impl true
  def practice_check(character) do
    cond do
      character.meta.vitals.jing < 80 ->
        {:error, "你的精神不够好，没法练习了。\n"}

      character.meta.vitals.qi < 30 ->
        {:error, "你现在口干舌燥，实在是太累了。\n"}

      true ->
        :ok
    end
  end

  # LPC `valid_learn(object me)`（源 jian-jia.c）
  @impl true
  def valid_learn(stats, _character) do
    cond do
      Stats.skill(stats, "tanqin-jifa") < 30 ->
        {:error, "你的弹琴技法水平太差，还是先练好再说吧！\n"}

      Stats.skill(stats, "tanqin-jifa") < Stats.skill(stats, "qiuyue-lai") ->
        {:error, "你的弹琴技法所有有限，无法领会更精妙的蒹葭。\n"}

      true ->
        :ok
    end
  end

  @impl true
  def query_action(level, rng \\ &:rand.uniform/1) do
    Kantele.Combat.Skill.pick_action(@actions, level, rng)
  end

  @doc "招式名 -> 招式数据（供 score/look 展示）"
  def actions(), do: @actions

  # ---------------------------------------------------------------------------
  # 歌谱技能效果钩子：do_effect/2
  # 对应 LPC jian-jia.c do_effect(object me)
  # 由 ItemActions.Play.maybe_do_effect/3 调用，对房间内所有目标广播琴韵文案。
  # 无伤害、无 lvl 门栓（对照 LPC 源码，do_effect 直接遍历房间角色）。
  # ---------------------------------------------------------------------------
  @impl true
  def do_effect(conn, character) do
    # LPC: obs = all_inventory(environment(me));
    targets = Room.characters_for_conn(conn)

    conn =
      Enum.reduce(targets, conn, fn target, acc ->
        # LPC: if (! obs[i]->is_character() || obs[i] == me || ! living(obs[i]))
        #               continue;
        if target.id == character.id or target.meta.combat.dead do
          acc
        else
          # LPC: tell_object(obs[i], HIC "但听琴韵中奏着「" HIW "蒹葭苍苍，白露为霜，所谓伊"
          #                            "人，在天一方……" HIC "」\n却不知琴韵何以如此缠绵，竟"
          #                            "似充满了思慕之情。\n" NOR);
          acc =
            Broadcast.publish(
              acc,
              "但听琴韵中奏着「蒹葭苍苍，白露为霜，所谓伊人，在天一方……」\n却不知琴韵何以如此缠绵，竟似充满了思慕之情。\n",
              n2: target.name
            )

          # LPC: if (obs[i]->query_temp("love") == me->query("id"))
          if PlayerMeta.get_temp(target.meta, "love") == character.id do
            # LPC: tell_object(obs[i], HIM "你心中蓦地一动：他琴中所提的「伊人」难道"
            #                            "是我么？\n" NOR);
            acc =
              Broadcast.publish(
                acc,
                "你心中蓦地一动：他琴中所提的「伊人」难道是我么？\n",
                n2: target.name
              )

            # LPC: message("vision", HIM "\n只见" HIM + obs[i]->name() + HIM "的脸微"
            #                          "微一红。\n" NOR, environment(obs[i]), ({obs[i]}));
            Broadcast.publish(
              acc,
              "\n只见#{target.name}的脸微微一红。\n",
              n1: character.name,
              n2: target.name
            )
          else
            acc
          end
        end
      end)

    # 恢复行动方作为 conn 的更新角色
    conn = put_character(conn, character)

    conn
  end

  @impl true
  def perform_list() do
    %{}
  end

  # ===== 原始 LPC 源码（逐行保留，禁止丢失信息；核对/移植后删除）=====
  # void do_effect(object me)
  # {
  #         object *obs;
  #         int i;
  #
  #         obs = all_inventory(environment(me));
  #         for (i = 0; i < sizeof(obs); i++)
  #         {
  #                 if (! obs[i]->is_character() || obs[i] == me || ! living(obs[i]))
  #                         continue;
  #
  #                 tell_object(obs[i], HIC "但听琴韵中奏着「" HIW "蒹葭苍苍，白露为霜，所谓伊"
  #                                     "人，在天一方……" HIC "」\n却不知琴韵何以如此缠绵，竟"
  #                                     "似充满了思慕之情。\n" NOR);
  #
  #                 if (obs[i]->query_temp("love") == me->query("id"))
  #                 {
  #                         tell_object(obs[i], HIM "你心中蓦地一动：他琴中所提的「伊人」难道"
  #                                             "是我么？\n" NOR);
  #
  #                         message("vision", HIM "\n只见" HIM + obs[i]->name() + HIM "的脸微"
  #                                           "微一红。\n" NOR, environment(obs[i]), ({obs[i]}));
  #
  #                         continue;
  #                 }
  #         }
  # }
end
