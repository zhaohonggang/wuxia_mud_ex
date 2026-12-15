defmodule Kantele.Character.SuicideCommand do
  @moduledoc """
  自杀：`suicide` / `suicide -f <密码>`（cmds/usr/suicide.c）

  LPC 流程：`main()` 先查 `is_busy()` → 查 `deep_inventory` 活人 → 非 `-f`
  显示警告；`suicide -f` → 索要管理密码（`input_to`，隐藏输入）→ 校验
  `ad_password` → 写 `suicide/time|last|from` 并以 callback busy 启动
  `slow_suicide`（15 秒内每 5 秒提醒、`halt` 可中止）→ 到期
  `UPDATE_D->remove_user(id)` 连锁删档 + rumor 广播（combat_exp>=1000）。

  EX 实现（#68–#70）：

  - 守卫顺序与 `main()` 一致：`Combat.busy?`（含本命令自身的倒计时 busy，
    见 `SuicideStepEvent.active?/1`）→ 携带活人检查 → 最后解析 `-f`/密码。
  - 携带检查对应 LPC `deep_inventory(me)` 的角色对象：EX 角色不进背包，
    等价来源是 `meta.carrying`（`Kantele.Character.Carry.carrying/1`），
    另保留背包内嵌 `:character` 实例的防御性检查。`Carry.carrying/1` 读的是
    `meta.carrying` 条目列表——条目本身就是「活人对象」的等价物，非空即拦截。
  - 密码沿用既有约定内联校验（`passwd` 写入明文 `meta.password`），不引入
    LPC 的隐藏 `input_to` 与 `crypt(ad_password)` 双密码模型——此为已登记的
    账号模型架构差异（见 `SuicideStepEvent` moduledoc），不伪装等价。
  - 校验通过后进入 15 秒倒计时（`SuicideStepEvent` 自投递 tick，`halt` 可中止），
    到期执行：告别语（含「炎黄群侠传」与 LPC 颜色码）→ combat_exp>=1000 时
    rumor 广播 + `data/logs/suicide.log` 审计日志 → 房间「化作轻烟」→
    `Characters.delete_by_name/1` 删档 → `halt` 断线。
  """

  use Kalevala.Character.Command

  import Kalevala.Character.Conn

  alias Kantele.Character.Carry
  alias Kantele.Character.Combat
  alias Kantele.Character.CommandView
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.SuicideStepEvent

  @hir "\e[1;31m"
  @hic "\e[1;36m"
  @hiy "\e[1;33m"
  @hiw "\e[1;37m"
  @nor "\e[0m"

  def run(conn, %{"rest" => rest}) do
    rest = String.trim(rest || "")

    cond do
      busy?(conn) ->
        busy_reply(conn)

      carrying_player?(conn.character) ->
        carrying_reply(conn)

      true ->
        dispatch(conn, rest)
    end
  end

  # 无参 run（bare）同样先过前置守卫：LPC main() 无条件先查 busy/携带。
  def run(conn, _params) do
    cond do
      busy?(conn) -> busy_reply(conn)
      carrying_player?(conn.character) -> carrying_reply(conn)
      true -> show_warning(conn)
    end
  end

  defp dispatch(conn, rest) do
    case String.split(rest, ~r/\s+/, parts: 2) do
      ["-f", password] ->
        check_password(conn, String.trim(password))

      ["-f"] ->
        ask_password(conn)

      _ ->
        show_warning(conn)
    end
  end

  # LPC: HIC "..."(HIY "suicide -f" HIC ")指令。\n\n" NOR（原文「这个人物」）
  defp show_warning(conn) do
    text =
      @hic <>
        "您选择永远死掉的自杀方式，这个人物的资料将永远删除，请务必\n" <>
        "考虑清楚，确定的话请输入完整的自杀(" <> @hiy <> "suicide -f" <> @hic <> ")指令。\n\n" <> @nor

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  # LPC: HIR "您选择永远死掉的自杀方式，这个人物的资料将永远删除，请务必\n"
  #      "考虑清楚，确定的话请输入您的管理密码：\n" NOR
  defp ask_password(conn) do
    text =
      @hir <>
        "您选择永远死掉的自杀方式，这个人物的资料将永远删除，请务必\n" <>
        "考虑清楚，确定的话请输入您的管理密码：\n" <> @nor

    conn
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
  end

  defp check_password(conn, ""), do: ask_password(conn)

  defp check_password(conn, password) do
    if password_matches?(conn.character, password) do
      start_countdown(conn)
    else
      # LPC: HIW "\n密码错误！请注意，自杀必须输入管理密码。\n\n"
      text = @hiw <> "\n密码错误！请注意，自杀必须输入管理密码。\n\n"

      conn
      |> render(CommandView, "text", %{text: text})
      |> prompt(CommandView, "prompt", %{})
    end
  end

  # LPC check_password 成功分支：tell_object 决定文案 + set_temp 三件套 + start_busy。
  # EX：session[:suicide] 为权威态，meta.temp[:suicide] 为镜像（对应单个 temp 键的
  # 分裂写法 suicide/time|last|from 在 EX 用一个 map 承载）；busy 语义由
  # session 存在性表达（见 busy?/1），不另设 combat.busy 整数轮次——否则
  # combat tick 会递减并提前解除守卫，与 15 秒窗口不一致。
  defp start_countdown(conn) do
    character = conn.character
    now = System.system_time(:second)
    state = %{started_at: now, last: 0, from: nil}

    new_meta =
      case character.meta do
        %PlayerMeta{} = meta -> PlayerMeta.put_temp(meta, :suicide, state)
        %{} = meta -> PlayerMeta.put_temp(meta, :suicide, state)
        _ -> character.meta
      end

    # LPC: HIR "\n你决定要自杀了，如果十五秒内不后悔(" HIC "halt停止" HIR ")，就真的永别了。\n\n" NOR
    text =
      @hir <>
        "\n你决定要自杀了，如果十五秒内不后悔(" <> @hic <> "halt停止" <> @hir <> ")，就真的永别了。\n\n" <> @nor

    conn
    |> put_character(%{character | meta: new_meta})
    |> put_session(:suicide, state)
    |> render(CommandView, "text", %{text: text})
    |> prompt(CommandView, "prompt", %{})
    |> SuicideStepEvent.schedule_first(%{character | meta: new_meta})
  end

  defp busy?(conn) do
    combat_busy =
      case conn.character.meta do
        %{combat: %Combat{busy: busy}} -> busy > 0
        %{combat: %{busy: busy}} when is_integer(busy) -> busy > 0
        _ -> false
      end

    combat_busy or SuicideStepEvent.active?(conn)
  end

  defp busy_reply(conn) do
    conn
    |> render(CommandView, "text", %{text: "你上一个动作还没完成。\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp carrying_reply(conn) do
    conn
    |> render(CommandView, "text", %{text: "你身上还有个大活人呢，想不开也别急呀？\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  defp password_matches?(character, password) do
    stored =
      case character.meta do
        %{password: stored} -> stored
        _ -> nil
      end

    is_binary(stored) and stored != "" and stored == password
  end

  # LPC: deep_inventory 里任一对象 userp/playerp（角色对象）即拦截。
  # EX 等价：meta.carrying 非空（条目即角色对象等价物），或背包内嵌 :character 实例。
  defp carrying_player?(character) when is_map(character) do
    Carry.carrying(character) != [] or
      Enum.any?(List.wrap(Map.get(character, :inventory)), fn item ->
        is_map(item) and Map.get(item, :character) != nil
      end)
  end

  defp carrying_player?(_), do: false
end
