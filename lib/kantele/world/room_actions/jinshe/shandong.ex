defmodule Kantele.World.RoomActions.Jinshe.Shandong do
  @moduledoc """
  `d/jinshe/shandong.c` 的 `do_think` / `do_pull`（`add_action("do_think","think")`、`add_action("do_pull","pull")`、`add_action("do_pull","ba")`）。

  ## do_think（`think map`）

  LPC 原文：

      if (arg != "map") return notify_fail("你要琢磨什么？\n");
      c_skill = (int)ob->query_skill("jinshe-jian", 1);
      if (! ob->can_improve_skill("jinshe-jian")) {
          message_vision("$N的实战经验不足，无法领悟石壁内容。\n", ob);
          return 1;
      }
      if (ob->query("jing") < 20) {
          message_vision("$N太累了，现在无法领悟石壁内容。\n", ob);
          return 1;
      }
      if (c_skill > 50) {
          message_vision("$N觉得石壁内容太肤浅了。\n", ob);
          return 1;
      }
      if (! SKILL_D("jinshe-jian")->valid_learn(ob)) return 0;
      message_vision("$N面对着石壁静思良久，对金蛇剑法似有所悟。\n", ob);
      ob->improve_skill("jinshe-jian", 1 + random(ob->query("int")));
      ob->receive_damage("jing", 15);
      return 1;

  ex 对应：

  - arg != "map" → `render("你要琢磨什么？\n")`
  - `!LearnGate.can_improve_skill?(stats, "jinshe-jian")` → 广播 @no_exp
  - jing < 20 → 广播 @too_tired
  - c_skill > 50 → 广播 @too_shallow
  - `JinsheJian.valid_learn/2` 不通过 → **ex 选择：把 SKILL_D 的拒绝文案告诉玩家**（LPC 为 `return 0` 静默；不丢失任何信息，仅增强反馈，见 `docs/comments/jinshe_comments.md`）
  - 否则 → 广播 @learned，`improve_skill("jinshe-jian", N)` 循环 N 次（N = 1 + random(int)，ex 中每次 +1），`receive_damage("jing", 15)` → `Vitals.damage(vitals, :jing, 15)`

  ## do_pull（`pull sword` / `ba sword`）

  房间 `create()` 置 `sword_count = 1`（石壁上插着唯一一柄金蛇剑，全服单件）。

  LPC 原文：

      if (arg != "sword") return notify_fail("你要拔什么？\n");
      if (query("sword_count") < 1) return notify_fail("剑好象已经被人拔走了。\n");
      if (me->query("neili") < 2000 || me->query_str() < 40) {
          message_vision("$N好奇心起，握住剑柄向外一拔，却是纹丝不动，竟似铸在石里一般。\n", me);
          me->set("neili", 0); return 1;
      }
      if (! ob = find_object(SWORD)) ob = load_object(SWORD);
      ob->move(me);
      message_vision("$N紧紧握住剑柄，潜运内力，嗤的一声响，拔了出来，剑柄下果然连有剑身。\n", me);
      me->add("neili", -1500);
      add("sword_count", -1);
      return 1;

  ex 对应：

  - arg != "sword" → `render("你要拔什么？\n")`
  - 房间 state `:sword_count`（nil 视为 1，即尚未被拔）< 1 → `render("剑好象已经被人拔走了。\n")`
  - neili < 2000 或 str < 40 → 广播 @too_weak，`set_neili(0)`
  - 否则 → 广播 @pulled，`Helpers.give_item("jinshe.items.jinshe_jian")` 入包，`deduct_neili(1500)`，房间 state `:sword_count` 置 0

  LPC `find_object/load_object(SWORD)` 再 `ob->move(me)` 的是全局唯一金蛇剑的 master 对象；ex 中每次 `give_item` 从 UCL 原型 `jinshe.items.jinshe_jian` 实例化一件入包，受 `sword_count` 单件门控，全服最多拔一次，行为等价。
  """
  use Kantele.World.RoomAction

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kantele.Character.Stats
  alias Kantele.Character.LearnGate
  alias Kantele.Character.SkillUpgrade
  alias Kantele.Character.Vitals
  alias Kantele.Combat.Skills.JinsheJian
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Break
  alias Kantele.World.RoomActions.Helpers

  @sword_item_id "jinshe.items.jinshe_jian"

  @sword_count_key :sword_count
  @default_sword_count 1

  # ---- do_pull 文案 ----
  @what_pull "你要拔什么？\n"
  @sword_gone "剑好象已经被人拔走了。\n"
  @too_weak "$N好奇心起，握住剑柄向外一拔，却是纹丝不动，竟似铸在石里一般。\n"
  @pulled "$N紧紧握住剑柄，潜运内力，嗤的一声响，拔了出来，剑柄下果然连有剑身。\n"

  # ---- do_think 文案 ----
  @what_think "你要琢磨什么？\n"
  @no_exp "$N的实战经验不足，无法领悟石壁内容。\n"
  @too_tired "$N太累了，现在无法领悟石壁内容。\n"
  @too_shallow "$N觉得石壁内容太肤浅了。\n"
  @learned "$N面对着石壁静思良久，对金蛇剑法似有所悟。\n"

  @impl true
  def run(conn, params), do: run(conn, params, &:rand.uniform/1)

  def run(conn, %{verb: verb, trailing: arg, room_id: room_id}, roll) do
    cond do
      verb == "think" -> do_think(conn, room_id, arg, roll)
      verb in ["pull", "ba"] -> do_pull(conn, room_id, arg)
      true -> :not_handled
    end
  end

  # ---------- do_pull ----------

  defp do_pull(conn, room_id, arg) do
    if String.trim(arg) != "sword" do
      Break.render(conn, @what_pull)
    else
      count = Room.get_state_by_id(room_id, @sword_count_key) || @default_sword_count

      cond do
        count < 1 ->
          Break.render(conn, @sword_gone)

        true ->
          char = Break.current(conn)
          neili = char.meta.vitals.neili
          str = Stats.str(char.meta.stats)

          cond do
            neili < 2000 or str < 40 ->
              conn
              |> Break.broadcast(room_id, @too_weak)
              |> Break.set_neili(0)

            true ->
              conn
              |> Break.broadcast(room_id, @pulled)
              |> Helpers.give_item(@sword_item_id)
              |> Break.deduct_neili(1500)
              |> then(fn c ->
                Room.put_state_by_id(room_id, @sword_count_key, 0)
                c
              end)
          end
      end
    end
  end

  # ---------- do_think ----------

  defp do_think(conn, room_id, arg, roll) do
    if String.trim(arg) != "map" do
      Break.render(conn, @what_think)
    else
      character = Break.current(conn)
      stats = character.meta.stats || Stats.new()
      c_skill = Stats.skill(stats, "jinshe-jian")

      cond do
        not LearnGate.can_improve_skill?(stats, "jinshe-jian") ->
          Break.broadcast(conn, room_id, @no_exp)

        character.meta.vitals.jing < 20 ->
          Break.broadcast(conn, room_id, @too_tired)

        c_skill > 50 ->
          Break.broadcast(conn, room_id, @too_shallow)

        true ->
          case JinsheJian.valid_learn(stats, character) do
            :ok ->
              int = Stats.int(stats)
              n = if int > 0, do: roll.(int), else: 1

              stats2 =
                Enum.reduce(1..n, stats, fn _, s ->
                  {s2, _improved} = SkillUpgrade.improve(s, "jinshe-jian")
                  s2
                end)

              vitals2 = Vitals.damage(character.meta.vitals, :jing, 15)

              character = %{
                character
                | meta: %{
                    character.meta
                    | stats: stats2,
                      vitals: vitals2
                  }
              }

              conn
              |> Break.broadcast(room_id, @learned)
              |> put_character(character)

            {:error, msg} ->
              Break.render(conn, msg)
          end
      end
    end
  end
end
