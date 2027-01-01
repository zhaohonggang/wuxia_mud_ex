defmodule Kantele.World.NpcActions.ShenlongJoin do
  @moduledoc """
  NPC 私有动作：`join`（神龙教入教，洪安通 / 苏荃）。

  LPC `do_join`（继承自 `F_MASTER`）→ `attempt_apprentice`：

      command("say 对对不起，我神龙教不对外收徒。");
      return 0;

  洪安通（`kungfu/class/shenlong/hong.c`）与 苏荃（`kungfu/class/shenlong/su.c`）
  的 `attempt_apprentice` 文案一致且均直接拒绝，后续门序/正邪/帮派等
  判断全部被注释掉，入教不可达。EX 如实复现：玩家在 `shenlong:dating`
  （洪安通）或 `shenlong:jushi`（苏荃）处输入 `join`，均得到 NPC 房间广播
  「对不起，我神龙教不对外收徒。」，不做任何状态变更，返回 `conn`（已处理，
  不放行全局命令）。

  注册于 `shenlong:dating`（洪安通）和 `shenlong:jushi`（苏荃）的 `join`。
  与 `RoomActions.Shenlong.Zhang3.Join`（章老三，`shenlong:zoulang`、`join shenlongjiao`）
  并无冲突：章老三按 `join shenlongjiao` 走 `set("shenlong/joined")` 入教，洪安通/
  苏荃直接拒绝，两套逻辑互不干扰。

  UCL 数据（已就绪）：
    - `data/world/clone_lib.ucl` `characters.shenlong_hong.init.add_actions = ["flatter","join"]`
    - `data/world/clone_lib.ucl` `characters.shenlong_su.init.add_actions = ["join"]`
  """

  use Kantele.World.NpcAction

  alias Kantele.World.NpcActions.Helpers

  @rooms ["shenlong:dating", "shenlong:jushi"]
  @npc_names ["洪安通", "苏荃"]
  @npc_aliases ["洪安通", "hong antong", "hong", "苏荃", "su quan", "su"]
  @refuse_msg "对不起，我神龙教不对外收徒。\n"

  @impl true
  def run(conn, %{room_id: room_id, trailing: _trailing, npc: npc}) when is_binary(room_id) do
    cond do
      room_id not in @rooms or not shenlong_npc?(npc) ->
        :not_handled

      true ->
        conn
        |> Helpers.say(room_id, npc_name(npc), String.trim_trailing(@refuse_msg))
    end
  end

  def run(_conn, _params), do: :not_handled

  defp shenlong_npc?(%{name: name, meta: meta}) do
    name in @npc_names or Enum.any?(aliases(meta), &(&1 in @npc_aliases))
  end

  defp shenlong_npc?(_npc), do: false

  defp aliases(%{aliases: aliases}) when is_list(aliases), do: aliases
  defp aliases(_meta), do: []

  defp npc_name(%{name: name}) when is_binary(name) and byte_size(name) > 0, do: name
  defp npc_name(_npc), do: hd(@npc_names)
end
