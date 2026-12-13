defmodule Kantele.Character.IdleCommand do
  @moduledoc """
  发呆神功：`idle <玩家> [次数]`（LPC `cmds/usr/idle.c`）。

  让目标玩家无法说话一段时间，成功率与施法者的 idle-force 等级和
  目标的 combat_exp/idle-force 相关。

  LPC 语义逐条对齐：

  - 施法者未被禁言（meta.env["ban_say"]）
  - 参数必需：<玩家>，缺省次数 n = 1
  - 目标存在（Presence.characters()，等价 find_player）
  - 次数 n >= 1
  - 冷却 10 秒（temp["last/idle"]）
  - 不能对自己
  - 不能对巫师（Access.wizardp/1）
  - idle-force 等级 > 0 且 >= 50
  - 等级 < 300 且目标不在同一房间 → 拒绝
  - jing >= 10 * n
  - learned_points + n <= potential
  - 设置 last/idle，扣 jing 10*n，加 learned_points n
  - 施法者 vision：$N 口中念念有词：!@#$%^&，什么意思？
  - 随机失败：random(lvl^2) + lvl^2 < target.combat_exp 或 random(lvl) + lvl/2 < target.idle-force
  - 成功：4 条随机 vision 文案之一（以目标为 $N/$P），目标 ban_say_until(lvl*n)，谣言频道广播
  """

  use Kalevala.Character.Command

  alias Kantele.Character.CommandView
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Admin.Access
  alias Kantele.Communication
  alias Kantele.Character.Presence

  @vision_caster "$N口中念念有词：!@#$%^&，什么意思？\n"

  @vision_targets [
    "天空突然出现了一个人头，恶狠狠的盯着$N，吓得$P目瞪口呆，一句话也说不上来。\n",
    "烟雾中突然窜出两个小鬼，一把抓住$N，道：走，该你去报到了！吓得$P口吐白沫，几乎晕了过去。\n",
    "一个人飞也似的跑了过来，大声喊道：$N！$N！你的股票又跌了！\n$P听了一跤摔在了地上，不住的抽搐！\n",
    "忽然警铃大作，由远及近，越来越响，$N登时脸色发白，说不出话来！\n"
  ]

  @cooldown 10
  @min_skill 50
  @remote_skill 300
  @max_ban_level 180

  def run(conn, params) do
    character = conn.character
    arg = Map.get(params, "arg", "") |> to_string() |> String.trim()

    {name, n} = parse_arg(arg)

    cond do
      ban_say?(character) ->
        reject(conn, "你现在无法说话。\n")

      is_nil(name) or name == "" ->
        reject(conn, "你要让哪个玩家发呆？\n")

      n < 1 ->
        reject(conn, "你要让别人发呆多久？\n")

      cooldown?(character) ->
        reject(conn, "如果你要连续使用发呆神功，请使用idle <玩家> <次数>\n")

      true ->
        target = find_player(name)

        cond do
          is_nil(target) ->
            reject(conn, "你要让哪个玩家发呆？\n")

          Map.get(target, :id) == Map.get(character, :id) ->
            reject(conn, "你大脑有水？\n")

          Access.wizardp(target) ->
            reject(conn, "你的发呆神功等级还没有那么高。\n")

          true ->
            lvl = Stats.skill(character.meta.stats || %Stats{}, "idle-force")

            cond do
              lvl <= 0 ->
                reject(conn, "你的先学好了发呆神功再说。\n")

              lvl < @min_skill ->
                reject(conn, "你的发呆神功水平太差，无法施展绝技。\n")

              lvl < @remote_skill and not same_room?(character, target) ->
                reject(conn, "你的发呆神功水平有限，无法施展奇术于千里之外！\n")

              jing_not_enough?(character, n) ->
                reject(conn, "你的精神太差，不能施展这一旷古神功。\n")

              potential_not_enough?(character, n) ->
                reject(conn, "你的潜能不够，无法施展这一旷古神功。\n")

              true ->
                {conn, _banned} = execute(conn, character, target, lvl, n)
                conn
            end
        end
    end
  end

  # ---- 参数解析：<名字> [n] ----

  defp parse_arg(""), do: {nil, 0}

  defp parse_arg(arg) do
    parts = String.split(arg, " ", parts: 2)
    name = hd(parts) |> String.trim()

    n =
      case tl(parts) do
        nil ->
          1

        [] ->
          1

        [rest] ->
          case Integer.parse(String.trim(rest)) do
            {n, ""} -> n
            _ -> 1
          end
      end

    {name, n}
  end

  # ---- 守卫 ----

  defp ban_say?(%{meta: meta}) do
    case Map.get(meta.env, "ban_say") do
      true ->
        until = Map.get(meta.env, "ban_say_until", 0)
        until == 0 or until > :os.system_time(:second)

      _ ->
        false
    end
  end

  defp cooldown?(%{meta: meta}) do
    temp = Map.get(meta, :temp) || %{}
    last = Map.get(temp, "last/idle", 0)
    :os.system_time(:second) - last < @cooldown
  end

  defp jing_not_enough?(%{meta: meta}, n) do
    vitals = Map.get(meta, :vitals)

    jing =
      case vitals do
        %Vitals{} -> vitals.jing
        _ -> 0
      end

    jing < 10 * n
  end

  defp potential_not_enough?(%{meta: meta}, n) do
    stats = Map.get(meta, :stats)
    learned = Map.get(stats, :learned_points, 0)
    potential = Map.get(stats, :potential, 0)
    learned + n > potential
  end

  defp same_room?(character, target) do
    Map.get(character, :room_id) == Map.get(target, :room_id)
  end

  # ---- 执行 ----

  defp execute(conn, character, target, lvl, n) do
    # 1. 设置冷却时间戳
    conn = set_last_idle(conn)

    # 2. 扣 jing
    conn = pay_jing(conn, 10 * n)

    # 3. 加 learned_points
    conn = add_learned_points(conn, n)

    # 4. 施法者 vision：$N = 施法者名字
    caster_msg = interpolate_caster(@vision_caster, character.name)

    conn =
      conn
      |> render(CommandView, "text", %{text: caster_msg})
      |> prompt(CommandView, "prompt", %{})

    # 5. 失败判定
    if failure?(lvl, target) do
      {failure(conn), nil}
    else
      # 6. 成功：随机目标 vision 文案（$N = 目标名字，$P = 目标性别代词）
      target_msg =
        Enum.random(@vision_targets)
        |> interpolate_target(target.name, gender_pronoun(target))

      conn = broadcast_vision(conn, target_msg)

      # 7. 目标禁言：lvl 封顶 180，乘以 n
      ban_level = min(lvl, @max_ban_level) * n
      banned_target = ban_target(target, ban_level)

      # 8. 存进 conn.private 供测试断言目标禁言状态
      conn = %{conn | private: Map.put(conn.private || %{}, :idle_banned_target, banned_target)}

      # 9. 施法者成功提示
      conn =
        conn
        |> render(
          CommandView,
          "text",
          %{text: "你的发呆神功成功了，#{target.name}现在被吓得说不上话来了！\n"}
        )
        |> prompt(CommandView, "prompt", %{})

      # 10. 谣言频道广播
      Communication.announce("rumor", "听说#{character.name}施展发呆神功，#{target.name}无辜受害。")

      {conn, banned_target}
    end
  end

  # ---- 失败分支 ----

  defp failure(conn) do
    conn
    |> render(CommandView, "text", %{text: "没有任何效果，看来你的发呆神功失败了！\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  # ---- 随机失败判定 ----

  defp failure?(lvl, target) do
    target_exp = combat_exp_of(target)
    target_idle = idle_force_of(target)

    # LPC: random(lvl * lvl) + lvl * lvl < ob->query("combat_exp")
    roll1 = :rand.uniform(lvl * lvl) - 1 + lvl * lvl
    # LPC: random(lvl) + lvl / 2 < ob->query_skill("idle-force", 1)
    roll2 = :rand.uniform(lvl) - 1 + div(lvl, 2)

    roll1 < target_exp or roll2 < target_idle
  end

  defp combat_exp_of(target) do
    case Map.get(target.meta || %{}, :stats) do
      %Stats{} = s -> s.combat_exp || 0
      %{} = s -> Map.get(s, :combat_exp, 0)
      _ -> 0
    end
  end

  defp idle_force_of(target) do
    case Map.get(target.meta || %{}, :stats) do
      %Stats{} = s -> Stats.skill(s, "idle-force")
      %{} = s -> Map.get(s, "idle-force", 0)
      _ -> 0
    end
  end

  # ---- 状态变更（纯函数，对 target struct）----

  defp set_last_idle(conn) do
    character = current(conn)
    now = :os.system_time(:second)
    temp = Map.get(character.meta, :temp) || %{}
    new_temp = Map.put(temp, "last/idle", now)
    new_meta = Map.put(character.meta, :temp, new_temp)
    put_character(conn, %{character | meta: new_meta})
  end

  defp pay_jing(conn, amount) do
    character = current(conn)
    meta = character.meta
    vitals = Map.get(meta, :vitals)

    new_vitals =
      case vitals do
        %Vitals{} = v -> Vitals.damage(v, :jing, amount)
        _ -> vitals
      end

    put_character(conn, %{character | meta: Map.put(meta, :vitals, new_vitals)})
  end

  defp add_learned_points(conn, n) do
    character = current(conn)
    meta = character.meta
    stats = Map.get(meta, :stats)

    new_stats =
      case stats do
        %Stats{} = s ->
          %{s | learned_points: (s.learned_points || 0) + n}

        _ ->
          stats
      end

    put_character(conn, %{character | meta: Map.put(meta, :stats, new_stats)})
  end

  defp ban_target(target, level) do
    until = :os.system_time(:second) + level
    env = Map.get(target.meta || %{}, :env) || %{}
    new_env = Map.put(env, "ban_say", true) |> Map.put("ban_say_until", until)
    new_meta = Map.put(target.meta || %Kantele.Character.PlayerMeta{}, :env, new_env)
    %{target | meta: new_meta}
  end

  # ---- 输出 ----

  defp reject(conn, text) do
    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp broadcast_vision(conn, text) do
    room_id = conn.character.room_id

    case Map.get(conn.private || %{}, :idle_broadcast) do
      fun when is_function(fun, 2) -> fun.(room_id, text)
      _ -> safe_tell_room(room_id, text, conn.character.pid)
    end

    conn
  end

  defp safe_tell_room(room_id, text, except_pid) do
    Kantele.World.Room.tell_room(%Kantele.World.Room{id: room_id}, text, except_pid)
  rescue
    _ -> :ok
  end

  defp gender_pronoun(target) do
    case Map.get(target.meta || %{}, :env) do
      %{"gender" => "女性"} -> "她"
      %{"gender" => g} when g in ["男性", "中性神", "无性"] -> "他"
      _ -> "他"
    end
  end

  # ---- 文案占位符替换 ----

  defp interpolate_caster(text, caster_name) do
    String.replace(text, "$N", caster_name)
  end

  defp interpolate_target(text, target_name, pronoun) do
    String.replace(text, "$N", target_name)
    |> String.replace("$P", pronoun)
    |> String.replace("$p", pronoun)
  end

  # `put_character/2` 只写 `conn.private.update_character`，
  # 多次改动必须串联读它。
  defp current(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current(%{character: character}), do: character

  # ---- find_player（等价 LPC find_player）----

  defp find_player(name) do
    key = name |> String.downcase() |> String.trim()

    characters =
      try do
        Presence.characters()
      rescue
        _ -> []
      end

    Enum.find(characters, fn c ->
      cname = to_string(c.name) |> String.downcase()
      cname == key
    end)
  end
end
