defmodule Kantele.Character.PerformCommand do
  @moduledoc """
  绝招命令：`perform <技能>.<招式>`

  两种写法等价：

  - `perform liuxin-jian.liu`（技能 id）
  - `perform sword.liu`（map_skill 的用法，映射到柳心剑法）

  另按 LPC `cmds/skill/perform.c` 支持左右互搏双招：

  - `perform <招式1> and <招式2>`
  - `perform <招式> twice`

  双招需要 `zuoyou-hubo` 等级 > 100、未习 `count`/无 `qinzong` 特技，
  且必须在战斗中；低等级时按 LPC 概率失败并忙乱一轮。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.SpecialSkills
  alias Kantele.Character.Stats
  alias Kantele.Combat.Broadcast
  alias Kantele.Combat.Skills

  @dual_msgs [
    "$N大喝一声，双手分使两招，一起攻出。\n",
    "$N双手齐出，分使不同招式，令人眼花缭乱。\n",
    "$N左右手分使两招，毫不停滞，宛如两人同时攻出。\n",
    "$N左手一招，右手一招，两招来路各异，令人难以低档！\n"
  ]

  def run(conn, %{"action" => action}) do
    action = String.trim(action)

    case split_dual(action) do
      {:dual, first, second} -> run_dual(conn, first, second)
      :single -> run_single(conn, action)
    end
  end

  defp run_single(conn, action) do
    case resolve_action(conn, action) do
      {:ok, conn} -> conn
      {:error, conn} -> conn
    end
  end

  defp resolve_action(conn, action) do
    case String.split(action, ".") do
      [key, move] when key != "" and move != "" ->
        resolve(conn, String.trim(key), String.trim(move))

      _ ->
        {:error, usage_error(conn)}
    end
  end

  # LPC perform.c 先匹配 `%s and %s`，再匹配 `%s twice`；`twice` 等价于
  # 同一个招式连施两次。
  defp split_dual(action) do
    cond do
      String.contains?(action, " and ") ->
        case String.split(action, " and ", parts: 2) do
          [first, second] ->
            first = String.trim(first)
            second = String.trim(second)

            if first != "" and second != "" do
              {:dual, first, second}
            else
              :single
            end
        end

      String.ends_with?(action, " twice") ->
        first = action |> String.replace_suffix(" twice", "") |> String.trim()

        if first == "", do: :single, else: {:dual, first, first}

      true ->
        :single
    end
  end

  defp run_dual(conn, first, second) do
    case dual_gate(conn) do
      {:error, conn} ->
        conn

      {:ok, conn, busy_before} ->
        case resolve_action(conn, first) do
          {:error, conn} ->
            conn

          {:ok, conn} ->
            conn =
              conn
              |> sync_character()
              |> broadcast_dual()
              |> set_busy(0)

            conn =
              case resolve_action(conn, second) do
                {:ok, conn} -> conn
                {:error, conn} -> conn
              end

            restore_busy(conn, busy_before)
        end
    end
  end

  defp dual_gate(conn) do
    character = conn.character
    stats = character.meta.stats
    lvl = Stats.skill(stats, "zuoyou-hubo")

    cond do
      lvl == 0 ->
        {:error, render_error(conn, "你要干什么？以为自己有三头六臂啊！\n")}

      Stats.skill(stats, "count") > 0 or SpecialSkills.owned?(character.attributes, "qinzong") ->
        {:error, render_error(conn, "你杂学太多，心头烦乱，难以分心二用。\n")}

      lvl <= 100 ->
        {:error, render_error(conn, "你的左右互搏修为太浅，难以分心二用。\n")}

      not Combat.fighting?(character.meta.combat) ->
        {:error, render_error(conn, "只有战斗中才能施展左右互搏。\n")}

      lvl < 360 and :rand.uniform(lvl) - 1 < 100 ->
        character = put_combat(character, Combat.start_busy(character.meta.combat, 1))

        conn =
          conn
          |> put_character(character)
          |> render_error("你试图分心二用，但是手就是不听使唤。\n")

        {:error, conn}

      true ->
        {:ok, conn, character.meta.combat.busy}
    end
  end

  defp broadcast_dual(conn) do
    character = current_character(conn)
    Broadcast.publish(conn, Enum.random(@dual_msgs), n1: character.name)
  end

  defp set_busy(conn, busy) do
    character = current_character(conn)
    combat = %{character.meta.combat | busy: busy}
    put_character(conn, put_combat(character, combat))
  end

  # LPC: busy = query_busy(); interrupt_busy(0); do_perform(and);
  #      if (busy > query_busy()) { interrupt_busy(0); start_busy(); }
  defp restore_busy(conn, busy_before) do
    character = current_character(conn)
    combat = character.meta.combat

    if busy_before > combat.busy do
      put_character(conn, put_combat(character, Combat.start_busy(combat, 1)))
    else
      conn
    end
  end

  defp sync_character(conn), do: %{conn | character: current_character(conn)}

  defp current_character(%{private: %{update_character: character}}) when not is_nil(character),
    do: character

  defp current_character(%{character: character}), do: character

  defp put_combat(character, combat), do: %{character | meta: %{character.meta | combat: combat}}

  defp resolve(conn, key, move) do
    stats = conn.character.meta.stats

    skill_id =
      cond do
        Skills.known?(key) -> key
        true -> Stats.mapped(stats, key)
      end

    module = skill_id && Skills.get(skill_id)

    cond do
      is_nil(module) ->
        {:error, render_error(conn, "你并没有使用这项武功。\n")}

      true ->
        # 解析动作串中的可选目标名：`perform sun-finger.heal <目标名>`
        # 目标名写入 conn.params，供绝招模块在 run/1 中读取（如疗伤需指定受疗者）。
        {move_name, target_name} = split_move_target(move)
        conn = maybe_set_target_param(conn, target_name)

        case Map.get(module.perform_list(), move_name) do
          nil ->
            {:error, render_error(conn, "这项武功中没有这一招。\n")}

          perform_module ->
            # D4: T5 需要 prepare_skill 预备，检查 prepared 状态
            case check_prepared(conn, perform_module) do
              {:ok, _} -> {:ok, perform_module.run(conn)}
              {:error, reason} -> {:error, render_error(conn, reason)}
            end
        end
    end
  end

  defp usage_error(conn) do
    conn
    |> render(CommandView, "text", %{text: "用法：perform <武功>.<招式>\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp check_prepared(conn, perform_module) do
    # 检查该绝招是否需要 prepare_skill 预备（查看 spec 的 gates）
    spec =
      if Code.ensure_loaded?(perform_module) and function_exported?(perform_module, :spec, 0) do
        perform_module.spec()
      else
        %{}
      end

    gates = Map.get(spec, :gates, [])

    case Enum.find(gates, fn gate -> elem(gate, 0) == :prepared end) do
      nil ->
        # 不需要 prepare，直接通过
        {:ok, :no_prepare_required}

      {_, usage, _message} ->
        # 需要该用法的预备
        perform_id = perform_id_of(perform_module)

        case Stats.prepared_perform(conn.character.meta.stats, usage) do
          nil ->
            {:error, "你尚未预备该招式用法（#{usage}），请先使用 prepare 命令预备。\n"}

          ^perform_id ->
            {:ok, :prepared}

          _ ->
            {:error, "预备的绝招与当前招式不符。\n"}
        end
    end
  end

  defp perform_id_of(perform_module) do
    case perform_module.__info__(:attributes)[:perform_id] do
      [id] when is_binary(id) ->
        id

      _ ->
        if Code.ensure_loaded?(perform_module) and function_exported?(perform_module, :spec, 0) do
          s = perform_module.spec()
          s.id
        end
    end
  end

  defp render_error(conn, message) do
    conn
    |> render(CommandView, "text", %{text: message})
    |> prompt(CommandView, "prompt", %{})
  end

  # 将 `move` 串拆分为招式名与可选目标名。
  # `"heal"`            → {"heal", nil}
  # `"heal zhangsan"`   → {"heal", "zhangsan"}
  # `"heal  zhangsan "` → {"heal", "zhangsan"}
  defp split_move_target(move) do
    case String.split(move, " ", parts: 2) do
      [move_name] -> {String.trim(move_name), nil}
      [move_name, target_name] -> {String.trim(move_name), String.trim(target_name)}
    end
  end

  # 将目标名写入 conn.params，供绝招模块在 run/1 中读取。
  defp maybe_set_target_param(conn, nil), do: conn

  defp maybe_set_target_param(conn, target_name) do
    params = Map.put(conn.params || %{}, "target", target_name)
    %{conn | params: params}
  end
end
