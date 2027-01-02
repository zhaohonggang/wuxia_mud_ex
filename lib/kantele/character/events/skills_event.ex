defmodule Kantele.Character.SkillsEvent do
  @moduledoc """
  师徒授艺事件

  - `skills/teach`：房间 -> 师父 NPC，校验后回执
  - `skills/learn-result`：师父 -> 学徒，落等级/潜能/绝招解锁
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kantele.Character.CommandView
  alias Kantele.Character.LearnGate
  alias Kantele.Character.Records
  alias Kantele.Character.Stats
  alias Kantele.Combat.Skills
  alias Kantele.SectMaster

  @max_teachable_levels 100
  @max_times 100

  @base_skills ~w(unarmed sword dodge parry force)

  # ---- 师父侧 ----

  def teach(conn, %{data: %{skill: skill, student_stats: student_stats} = data}) do
    character = conn.character
    reply_to = Map.fetch!(data, :reply_to)
    times = Map.get(data, :times, 1)
    student_vitals = Map.get(data, :student_vitals)
    student_env = Map.get(data, :student_env)
    student_spouse = Map.get(data, :student_spouse)
    student_character_value = Map.get(data, :student_character)
    student_marks = Map.get(data, :student_marks)
    student_equipped = Map.get(data, :student_equipped)

    # #925 顾炎武学费门：师父进程只见房间 Trim 快照，学生铜钱须随事件带入。
    student_coins = Map.get(data, :student_coins)
    # #738/#741 华山 recognize_apprentice：一次性拒绝标记存 meta.temp。
    student_temp = Map.get(data, :student_temp)
    # 师父进程里拿不到学生的完整 character（房间上下文是 Trimmed 版），
    # 只能由命令层随事件把 valid_learn/2 需要的切片带过来：
    # vitals(max_neili) / env(gender) / spouse(couple) / combat.equipped(持械门)
    # / character(人格门) / marks(`can_learn/...`、`can_perform/...` 习得门)。
    student_character = %{
      meta: %{
        vitals: student_vitals,
        env: student_env,
        spouse: student_spouse,
        character: student_character_value,
        marks: student_marks || %{},
        combat: %{equipped: student_equipped || %{}}
      }
    }

    module = Skills.get(skill)
    base_skill? = skill in @base_skills
    # b2 捆绑门槛：潜能池(b1)/经验门(b4)/内功互斥(b5)，快照判定
    gate = LearnGate.snapshot_gate(student_stats, skill)

    # F3 切片 3：门派/等级门槛收敛到 SectMaster.teachable?/3
    # （同门派非嫡传 prevent_learn? + 师父已不高于学生，skills_event.ex:38-69）
    student_family = Map.get(data, :student_family)

    case SectMaster.teachable?(
           character,
           %{
             meta: %{
               family: student_family,
               stats: student_stats,
               marks: student_marks || %{},
               coins: student_coins,
               # #738/#741 华山 recognize_apprentice 读性格（阴险奸诈/光明磊落）与
               # 一次性拒绝 temp（have_asked_feng）。
               character: student_character_value,
               temp: student_temp || %{}
             }
           },
           skill
         ) do
      {:error, message} ->
        reply(reply_to, message)
        conn

      # #738/#741 首授门的「拒绝 + 副作用」：如风清扬拒绝时置 have_asked_feng，
      # 拒绝台词照常回显，副作用投回学生进程落地。
      {:refuse, message, effects} ->
        emit_effects(reply_to, effects)
        reply(reply_to, message)
        conn

      # #879 条件 no_teach 解锁：放行授艺，并在授艺成功后给学生落解锁 mark。
      # mark 为 nil 表示「已持有 mark」分支（无需再写）；非 nil 为「本次 exp 达标」分支。
      {:unlock, learned, mark} ->
        do_teach(
          conn,
          module,
          base_skill?,
          skill,
          times,
          student_stats,
          student_character,
          gate,
          reply_to,
          {learned, mark}
        )

      # #925 顾炎武收费型 recognize：额外携带 temp 副作用（先删 mark/顾，
      # 付款成功再写回），由学生进程经 trap/effect 落地。
      {:unlock, learned, mark, effects} ->
        do_teach(
          conn,
          module,
          base_skill?,
          skill,
          times,
          student_stats,
          student_character,
          gate,
          reply_to,
          {learned, mark},
          effects
        )

      :ok ->
        do_teach(
          conn,
          module,
          base_skill?,
          skill,
          times,
          student_stats,
          student_character,
          gate,
          reply_to,
          nil
        )
    end
  end

  # E1: 把 session 态 conditions 并入 student_character 快照，供 valid_learn 读取
  # （如 qiankun-danuoyi 的 query_condition("qiankun-except")）。零波及其余技能。
  defp with_conditions(character, conn) do
    Map.put(character, :conditions, get_session(conn, "conditions") || %{})
  end

  defp do_teach(
         conn,
         module,
         base_skill?,
         skill,
         times,
         student_stats,
         student_character,
         gate,
         reply_to,
         unlock,
         effects \\ []
       ) do
    emit_effects(reply_to, effects)
    character = conn.character

    cond do
      is_nil(module) and not base_skill? ->
        reply(reply_to, "「#{skill_title(skill)}」？老朽没听说过这门功夫。\n")
        conn

      not teaches?(character.meta.stats, skill) ->
        reply(reply_to, "这一门功夫老夫已不弱于你，没什么可教的了。\n")
        conn

      Stats.skill(character.meta.stats, skill) <= Stats.skill(student_stats, skill) ->
        reply(reply_to, "这一门功夫你已不弱于老夫，没什么可教的了。\n")
        conn

      gate != :ok ->
        {:error, message} = gate
        reply(reply_to, message)
        conn

      base_skill? ->
        grant(
          reply_to,
          character,
          skill,
          teachable(times, character.meta.stats, student_stats, skill),
          unlock
        )

        conn

      true ->
        case module.valid_learn(student_stats, with_conditions(student_character, conn)) do
          :ok ->
            grant(
              reply_to,
              character,
              skill,
              teachable(times, character.meta.stats, student_stats, skill),
              unlock
            )

            conn

          {:error, message} ->
            reply(reply_to, message)
            conn
        end
    end
  end

  # #925 学费 temp 副作用：NPC 进程不直接改学生 meta，投回学生进程执行。
  defp emit_effects(_reply_to, effects) when not is_list(effects) or effects == [], do: :ok

  defp emit_effects(reply_to, effects) do
    send(reply_to, %Kalevala.Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: effects}
    })

    :ok
  end

  # 师生差距决定本次最多能授几级（学生侧潜能逐级校验）
  defp teachable(requested, teacher_stats, student_stats, skill) do
    gap = Stats.skill(teacher_stats, skill) - Stats.skill(student_stats, skill)
    max(min(requested, gap), 0)
  end

  defp grant(reply_to, _teacher, _skill, times, _unlock) when times < 1 do
    reply(reply_to, "这一门功夫你已不弱于老夫，没什么可教的了。\n")
  end

  defp grant(reply_to, teacher, skill, times, unlock) do
    text =
      if times > 1 do
        "#{teacher.name}细心指点你#{skill_title(skill)}的要诀，你连听了 #{times} 讲。\n"
      else
        "#{teacher.name}细心指点你#{skill_title(skill)}的要诀。\n"
      end

    # #879 条件 no_teach 解锁：LPC try_to_learn_* 在 exp 达标时 say + set mark 后 return 0
    # （本次调用只解锁、不授艺）。host 先回显 learned 台词，再给学生落解锁 mark；
    # 已持有 mark 的分支（mark 为 nil）不重复写。
    text =
      case unlock do
        {learned, _mark} when is_binary(learned) and byte_size(learned) > 0 -> learned <> text
        _ -> text
      end

    reply(reply_to, text)

    case unlock do
      {_learned, mark} when is_binary(mark) and byte_size(mark) > 0 ->
        send(reply_to, %Kalevala.Event{
          from_pid: self(),
          topic: "skills/unlock-mark",
          data: %{mark: mark}
        })

      _ ->
        :ok
    end

    send(reply_to, %Kalevala.Event{
      from_pid: self(),
      topic: "skills/learn-result",
      data: %{skill: skill, times: times}
    })
  end

  defp teaches?(stats, skill), do: Stats.skill(stats, skill) > 0

  defp reply(pid, message) do
    send(pid, %Kalevala.Event{
      from_pid: self(),
      topic: "skills/learn-result",
      data: %{skill: nil, failure_message: message}
    })
  end

  # ---- 学徒侧 ----

  def learn_result(conn, %{data: %{skill: nil, failure_message: message}}) do
    conn =
      if is_binary(message) and message != "" do
        render(conn, CommandView, "text", %{text: message})
      else
        conn
      end

    prompt(conn, CommandView, "prompt", %{})
  end

  def learn_result(conn, %{data: %{skill: skill}} = event) do
    character = conn.character
    times = Map.get(event.data, :times, 1)

    before_known? = Stats.perform_known?(character.meta.stats, "liuxin-jian/liu")

    vitals0 = character.meta.vitals
    stats0 = character.meta.stats

    {vitals, stats, character, learned} =
      learn_levels(vitals0, stats0, character, skill, times, 0)

    # 技能升级回调产生的 tell_object 文案侧载在 stats.skill_notices，取走后拼进授艺回显。
    {stats, skill_notices} = Stats.take_notices(stats)

    if learned == 0 do
      {:halt, message} = halt_reason(vitals0, stats0, skill)

      conn
      |> render(CommandView, "text", %{text: message})
      |> prompt(CommandView, "prompt", %{})
    else
      stats = maybe_unlock_perform(skill, stats)
      vitals = Kantele.Character.Vitals.recalculate_max_neili(vitals, stats, character)

      meta =
        character.meta
        |> Map.put(:stats, stats)
        |> Map.put(:vitals, vitals)
        |> Map.put(:combat, character.meta.combat)

      character = %{character | meta: meta}
      Records.save(character)

      extra =
        case not before_known? and Stats.perform_known?(stats, "liuxin-jian/liu") do
          true -> "剑意涌动之间，你领悟了绝招「柳浪闻莺」！（perform liuxin-jian.liu）\n"
          false -> ""
        end

      qty_text = if learned > 1, do: "（×#{learned}）", else: ""
      tail = partial_text(learned, times)

      conn
      |> put_character(character)
      |> render(CommandView, "text", %{
        text:
          "你的#{skill_title(skill)}进步了！#{qty_text}#{tail}#{extra}#{Kantele.Character.SkillUpgrade.notices_text(skill_notices)}"
      })
      |> prompt(CommandView, "prompt", %{})
    end
  end

  # #879 条件 no_teach 解锁的落 mark（对照 miao.c try_to_learn_* 的
  # `ob->set("can_learn/<family>/<skill>", 1)`）。师父侧 exp 达标时发本事件，
  # 学生侧写 meta.marks 后落盘；幂等（重复写同值无副作用）。
  def unlock_mark(conn, %{data: %{mark: mark}}) when is_binary(mark) and byte_size(mark) > 0 do
    character = conn.character
    meta = Kantele.Character.put_mark(character.meta, mark, 1)
    character = %{character | meta: meta}
    Records.save(character)

    put_character(conn, character)
  end

  def unlock_mark(conn, _event), do: conn

  # 逐级学习：潜能池(b1)/耗精(b3)/经验门(b4) 任一不过即停，已学部分保留
  defp learn_levels(vitals, stats, character, _skill, remaining, n) when remaining < 1,
    do: {vitals, stats, character, n}

  defp learn_levels(vitals, stats, character, skill, remaining, n) do
    case LearnGate.level_gate(vitals, stats, skill) do
      :ok ->
        {vitals, stats} = LearnGate.pay_level(vitals, stats, skill)

        {stats, character, _gained?, _notices} =
          Kantele.Character.SkillUpgrade.improve(stats, skill, character)

        learn_levels(vitals, stats, character, skill, remaining - 1, n + 1)

      {:halt, _message} ->
        {vitals, stats, character, n}
    end
  end

  # 全部没学成时给出具体原因（与 level_gate 同源）
  defp halt_reason(vitals, stats, skill) do
    case LearnGate.level_gate(vitals, stats, skill) do
      {:halt, message} -> {:halt, message}
      _ -> {:halt, "然而你今天太累了，无法再进行任何学习了。\n"}
    end
  end

  defp partial_text(learned, times) when learned < times and learned > 0,
    do: "\n但是你今天太累了，学习了 #{learned} 次以后只好先停下来。\n"

  defp partial_text(_, _), do: ""

  defp maybe_unlock_perform("liuxin-jian", stats) do
    unlock_level = Kantele.Combat.Skills.LiuxinJian.perform_unlock_level()

    if Stats.skill(stats, "liuxin-jian") >= unlock_level do
      Stats.learn_perform(stats, "liuxin-jian/liu")
    else
      stats
    end
  end

  defp maybe_unlock_perform(_skill, stats), do: stats

  defp skill_title("liuxin-jian"), do: "柳心剑法"
  defp skill_title("liuxi-neigong"), do: "柳溪内功"
  defp skill_title("sword"), do: "基本剑法"
  defp skill_title("force"), do: "基本内功"
  defp skill_title(other), do: other

  @doc false
  def max_teachable_levels(), do: @max_teachable_levels

  @doc false
  def max_times(), do: @max_times
end
