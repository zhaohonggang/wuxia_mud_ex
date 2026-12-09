defmodule Kantele.Combat.Skills.LinjiZhuang do
  @moduledoc """
  临济十二庄（对照 `kungfu/skill/linji-zhuang.c`）

  内功载体：`valid_enable("force")`；仅可学不可练。
  `valid_force` 接受 武当心法/峨眉心法/太极神功 共存。

  核对说明：
  - `mahayana` 等级与 `np <= nh` 判定、以及分层名称（天地/之心/龙鹏/风云/大小/幽冥庄）未实现。
  - powerup 中 `di` 计算依赖性别与 `mahayana`（`me->query("sex")` 判定），
    本模型简化为 `di = skill/2 + skill2/10`（封顶 100）。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @impl true
  def id(), do: "linji-zhuang"

  @impl true
  def valid_enable(usage), do: usage == "force"

  @impl true
  def valid_force(force), do: force in ["wudang-xinfa", "emei-xinfa", "taiji-shengong"]

  @impl true
  def valid_learn(stats, character) do
    cond do
      # LPC `if (me->query("gender") != "女性")` —— 缺字段/nil 也按「非女性」拒，
      # 不是只有「男性」才拒（E4 曾误收紧为 == "男性"，导致 partial_batch1 回归）。
      gender_of(character) != "女性" ->
        {:error, "你非女子，不能练习临济十二庄。\n"}

      true ->
        valid_learn(stats)
    end
  end

  @impl true
  def valid_learn(stats) do
    force = Stats.skill(stats, "force")
    level = Stats.skill(stats, id())
    mahayana = Stats.skill(stats, "mahayana")

    cond do
      force < 40 ->
        {:error, "你的基本内功火候还不够，无法领会临济十二庄。\n"}

      mahayana < level && mahayana < 200 ->
        {:error, "你的大乘涅磐功修为不够，无法领会更高深的临济十二庄。\n"}

      true ->
        :ok
    end
  end

  defp gender_of(%{meta: %{env: %{gender: gender}}}) when is_binary(gender), do: gender
  defp gender_of(_), do: nil

  # LPC `me->query("sex")`：`env` 里的 %{名字 => 次数} 记录，非空即真。
  defp sex_recorded?(%{meta: %{env: env}}) when is_map(env) do
    case Map.get(env, "sex") || Map.get(env, :sex) do
      map when is_map(map) -> map_size(map) > 0
      _ -> false
    end
  end
  defp sex_recorded?(_), do: false

  @doc "只能学(learn)不能练（LPC practice_skill 返回失败）"
  @impl true
  def practice_cost(), do: nil

  # LPC `query_neili_improve(object me)`（源 linji-zhuang.c）：
  # `query("sex")` 非空 → 0；否则按 21 档计算后 **+500**。
  @impl true
  def query_neili_improve(stats, character) do
    if sex_recorded?(character) do
      0
    else
      lvl = Stats.skill(stats, "linji-zhuang")
      div(div(lvl * lvl * 15 * 21, 100), 200) + 500
    end
  end

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def exert_list() do
    %{"powerup" => Kantele.Combat.Skills.LinjiZhuang.Powerup}
  end

  # LPC `skill_improved`：30/60/90/120/150/180 级分层播「已练成 N 庄」文案（HIG）。
  @impl true
  def skill_improved(stats, _context) do
    lvl = Stats.skill(stats, "linji-zhuang")
    {stats, linji_notices(lvl)}
  end

  defp linji_notices(30), do: ["\e[1;32m你已经把天地庄练成了！\e[0m\n"]
  defp linji_notices(60), do: ["\e[1;32m你已经把之心庄练成了！\e[0m\n"]
  defp linji_notices(90), do: ["\e[1;32m你已经把龙鹏庄练成了！\e[0m\n"]
  defp linji_notices(120), do: ["\e[1;32m你已经把风云庄练成了！\e[0m\n"]
  defp linji_notices(150), do: ["\e[1;32m你已经把大小庄练成了！\e[0m\n"]
  defp linji_notices(180), do: ["\e[1;32m你已经把幽冥庄练成了！\e[0m\n"]
  defp linji_notices(_), do: []
end

defmodule Kantele.Combat.Skills.LinjiZhuang.Powerup do
  @moduledoc """
  运功「powerup」（对照 `kungfu/skill/linji-zhuang/powerup.c`）

  需 100 内力，耗 100；attack=linji/3, dodge=linji/3, damage=di，
  其中 di = linji/2 + mahayana/10（封顶 100）；持续 linji 秒；
  战斗中 busy 1..3 轮。
  """

  use Kantele.Combat.Performs.Simple,
    spec: %Kantele.Combat.Performs.Spec{
      id: "linji-zhuang/powerup",
      gates: [
        {:neili_min, 100, "你的内力不够。\n"},
        {:no_buff, "powerup", "你已经在运功中了。\n"}
      ],
      costs: %{neili: 100},
      effects: [
        {:buff, "powerup",
         %{
           attack: {:div, {:skill, "linji-zhuang"}, 3},
           dodge: {:div, {:skill, "linji-zhuang"}, 3},
           damage: {:add, {:div, {:skill, "linji-zhuang"}, 2}, {:div, {:skill, "mahayana"}, 10}}
         }}
      ],
      busy: {:if_fighting, {:random, 1, 3}},
      duration: {:skill, "linji-zhuang"},
      expire_message: "你的临济庄运行完毕，将内力收回丹田。\n",
      message: "$N微一凝神，运起临济庄，一声娇喝，四周的空气仿佛都凝固了！\n"
    }
  end
