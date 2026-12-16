defmodule Kantele.Npc.Master do
  @moduledoc """
  师门掌门/师父（对应 `feature/master.c`）

  - `prevent_learn?/2`: 是否阻止向我学习。若非我嫡传但同门派 -> 阻止
  - `attempt_detach/2`: 叛师处理，返回
    `{:noop}`（非我弟子） / `{:detach, %{penalty?: bool}}`（执行叛师）

  副作用（skill_expell_penalty、unconcious、删除 family/gongxian/quest、
  置 title）由宿主执行。
  """

  alias Kantele.Character.Family

  @doc "prevent_learn：非嫡传但同门派 -> 阻止 (`true`)"
  def prevent_learn?(my_family, _me_family, asker_family) do
    not Family.is_apprentice_of?(my_family, asker_family) and
      Family.has_family?(asker_family) and
      Family.same_family?(my_family, asker_family)
  end

  # LPC ansi.h 的 HIY/CYN/NOR（与命令层本地色标同源，SGR 码直译：
  # HIC 等高亮色为 "1;3x"，CYN 为普通青 "36"）
  @hiy "\e[1;33m"
  @cyn "\e[36m"
  @nor "\e[0m"

  @doc """
  attempt_detach 的场景文案序列（对应 feature/master.c:30-46）：

      command("sigh")                                   （恒）
      say 既然如此，我也不便强留，你走吧！                （罚时）
      say 不过走之前你得先把你学到的武功留下！             （罚时）
      message_vision 一指废功（HIY 点穴 + CYN 宣言）      （罚时）
      say 走吧走吧！走了就不要再回来！                     （恒）

  `$N`/`$n` 占位由调用方按广播通道替换：师父为说话者（非当前
  conn 角色），以 `{npc}` + master_name 预替换式发出（与
  Helpers.broadcast_vision 的 SPEAKER 模式一致）；
  行动者（弟子）为 `{npc}` 延迟渲染（echo「你」/listen 名）。
  """
  def detach_scene(master_name, penalty?) do
    # sigh 为师父动作（command("sigh")），说话人/行动者均为师父，
    # 故以 master_name 直出（不能用 {npc}，那是弟子在 VisionView 的回显）
    base = ["#{master_name}叹了口气。\n"]

    lines =
      if penalty? do
        [
          "#{master_name}说道：既然如此，我也不便强留，你走吧！\n",
          "#{master_name}说道：不过走之前你得先把你学到的武功留下！\n",
          @hiy <>
            "\n" <>
            master_name <>
            @hiy <>
            "一声大喝，陡然一指正点在{npc}" <>
            @hiy <>
            "的檀中大穴上。\n\n" <>
            @nor <>
            @cyn <>
            master_name <>
            @cyn <>
            "说道：你的武功我已给你废掉，今后你我再无师徒之份。\n" <> @nor
        ]
      else
        []
      end

    base ++ lines ++ ["#{master_name}说道：走吧走吧！走了就不要再回来！\n"]
  end

  @doc "attempt_detach：叛师处理决策"
  def attempt_detach(my_family, asker_family, old_family) do
    if Family.is_apprentice_of?(my_family, asker_family) do
      # LPC: old_family_name 未设或与当前门派不同 -> 罚武功
      penalty? = old_family == nil or old_family != Family.name(asker_family)

      {:detach, %{penalty?: penalty?}}
    else
      {:noop}
    end
  end
end
