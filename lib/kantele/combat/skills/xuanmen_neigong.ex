defmodule Kantele.Combat.Skills.XuanmenNeigong do
  @moduledoc """
  玄门内功（对照 `kungfu/skill/xuanmen-neigong.c`）

  内功载体：`valid_enable("force")`；仅可学不可练。
  `valid_force` 接受 全真心法/段氏心法/枯荣禅功/素心诀/玉女心经/先天功 共存。

  核对说明：
  - LPC `valid_learn` 的「无性」性别限制按 `meta.env[:gender]` 实装（>29 级拒绝）；
    引擎无 LPC `::valid_learn` 的父类附加检查（`can_learn` 系列），此层未迁移。
  - `query_neili_improve` 成长公式未接入。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @impl true
  def id(), do: "xuanmen-neigong"

  @impl true
  def valid_enable(usage), do: usage == "force"

  @impl true
  def valid_force(force),
    do:
      force in [
        "quanzhen-xinfa",
        "duanshi-xinfa",
        "kurong-changong",
        "suxin-jue",
        "yunv-xinjing",
        "xiantian-gong"
      ]

  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())

    cond do
      Stats.skill(stats, "force") < 60 ->
        {:error, "你的基本内功火候还不够。\n"}

      gender_of(character) == "无性" and lvl > 29 ->
        {:error, "你无根无性，阴阳不调，难以领会高深的玄门内功。\n"}

      true ->
        :ok
    end
  end

  defp gender_of(%{meta: %{env: %{gender: gender}}}) when is_binary(gender), do: gender
  defp gender_of(_), do: "男性"

  @doc "只能学(learn)不能练（LPC practice_skill 返回失败）"
  @impl true
  def practice_cost(), do: nil

  # LPC `query_neili_improve(object me)`（源 xuanmen-neigong.c）：`lvl*lvl*15*8/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "xuanmen-neigong")

    div(div(lvl * lvl * 15 * 8, 100), 200)
  end

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def exert_list() do
    %{"powerup" => Kantele.Combat.Skills.XuanmenNeigong.Powerup}
  end
end

defmodule Kantele.Combat.Skills.XuanmenNeigong.Powerup do
  @moduledoc """
  运功「powerup」（对照 `kungfu/skill/xuanmen-neigong/powerup.c`）

  需 150 内力，耗 100；临时提升 attack=dodge=parry=玄门/4，持续 玄门 秒；
  战斗中 busy 1..3 轮。
  """

  use Kantele.Combat.Performs.Simple,
    spec: %Kantele.Combat.Performs.Spec{
      id: "xuanmen-neigong/powerup",
      gates: [
        {:neili_min, 150, "你的内力不够。\n"},
        {:no_buff, "powerup", "你已经在运功中了。\n"}
      ],
      costs: %{neili: 100},
      effects: [
        {:buff, "powerup",
         %{
           attack: {:div, {:skill, "xuanmen-neigong"}, 4},
           dodge: {:div, {:skill, "xuanmen-neigong"}, 4},
           parry: {:div, {:skill, "xuanmen-neigong"}, 4}
         }}
      ],
      busy: {:if_fighting, {:random, 1, 3}},
      duration: {:skill, "xuanmen-neigong"},
      expire_message: "你的玄门内功运行完毕，将内力收回丹田。\n",
      message: "$N暗自凝神，运起玄门正宗内功，将全身潜力尽数提起。\n"
    }
end
