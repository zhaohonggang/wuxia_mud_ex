defmodule Kantele.Character.HpCommand do
  @moduledoc """
  状态命令：`hp`（LPC `cmds/usr/hp.c`）

  展示精气/气血/内力/食物/潜能与愤怒状态。简化点：
  不做 LPC 的 `-m`/`-g` 巫师参数与死亡保护明细。

  ## 愤怒行（hp.c:220-234）

      if (craze = me->query_craze())
      {
          if (me->is_most_craze())
              sp += "【 愤 怒 】  " + (character=="光明磊落" ? "竖发冲冠" : "怒火中烧");
          else
              sp += "【 愤 怒 】 craze/ max (+jianu)";
      }
      else
          sp += "【 平 和 】   ---------";

  取值统一走 `Kantele.Combat.Craze`（见 `docs/combat-jianu-craze-移植计划.zh-CN.md`）。
  """

  use Kalevala.Character.Command

  alias Kantele.Character.HpView
  alias Kantele.Combat.Craze

  def run(conn, _params) do
    character = conn.character
    stats = character.meta.stats
    craze = Craze.current(character)
    max_craze = Craze.max_craze(Craze.personality(character))

    conn
    |> render(HpView, "display", %{
      name: character.name,
      vitals: character.meta.vitals,
      combat_exp: stats.combat_exp,
      potential: stats.potential,
      learned_points: stats.learned_points || 0,
      # 愤怒状态：0 = 平和；满 = 「竖发冲冠 / 怒火中烧」；未满 = 数值 + 每击投入
      craze: craze,
      max_craze: max_craze,
      jianu: Craze.jianu(character),
      most_craze: Craze.most?(character),
      personality: Craze.personality(character)
    })
  end
end
