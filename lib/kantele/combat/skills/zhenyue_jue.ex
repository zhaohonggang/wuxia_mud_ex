defmodule Kantele.Combat.Skills.ZhenyueJue do
  @moduledoc """
  镇岳诀（对照 `kungfu/skill/zhenyue-jue.c`）

  内功载体：`valid_enable("force")`；仅可学不可练。
  `valid_force` 接受 华山心法/衡山心法/嵩山心法/寒冰真气/紫霞神功 共存。

  核对说明：
  - LPC `valid_learn` 的「无性」性别限制按 `meta.env[:gender]` 实装（>99 级拒绝）；
    引擎无 LPC `::valid_learn` 的父类附加检查（`can_learn` 系列），此层未迁移。
  """

  use Kantele.Combat.Skill

  alias Kantele.Character.Stats

  @impl true
  def id(), do: "zhenyue-jue"

  @impl true
  def valid_enable(usage), do: usage == "force"

  @impl true
  def valid_force(force),
    do:
      force in [
        "huashan-xinfa",
        "henshan-xinfa",
        "songshan-xinfa",
        "hanbing-zhenqi",
        "zixia-shengong"
      ]

  @impl true
  def valid_learn(stats, character) do
    lvl = Stats.skill(stats, id())

    cond do
      gender_of(character) == "无性" and lvl > 99 ->
        {:error, "你无根无性，阴阳不调，难以领会高深的镇岳诀。\n"}

      Stats.skill(stats, "force") < 70 ->
        {:error, "你的基本内功火候还不够。\n"}

      true ->
        :ok
    end
  end

  defp gender_of(%{meta: %{env: %{gender: gender}}}) when is_binary(gender), do: gender
  defp gender_of(_), do: "男性"

  @doc "只能学(learn)不能练（LPC practice_skill 返回失败）"
  @impl true
  def practice_cost(), do: nil

  # LPC `query_neili_improve(object me)`（源 zhenyue-jue.c）：`lvl*lvl*15*10/100/200`，逐步整除。
  @impl true
  def query_neili_improve(stats, _character) do
    lvl = Stats.skill(stats, "zhenyue-jue")

    div(div(lvl * lvl * 15 * 10, 100), 200)
  end

  @impl true
  def query_action(_level, _rng \\ &:rand.uniform/1), do: %{}

  @impl true
  def exert_list() do
    %{"powerup" => Kantele.Combat.Skills.ZhenyueJue.Powerup}
  end
end

defmodule Kantele.Combat.Skills.ZhenyueJue.Powerup do
  @moduledoc """
  运功「powerup」（对照 `kungfu/skill/zhenyue-jue/powerup.c`）

  需 150 内力，耗 100；临时提升 attack=defense=镇岳/3，持续 镇岳 秒；
  战斗中 busy 1..3 轮。
  """

  use Kantele.Combat.Performs.Simple,
    spec: %Kantele.Combat.Performs.Spec{
      id: "zhenyue-jue/powerup",
      gates: [
        {:neili_min, 150, "你的内力不够。\n"},
        {:no_buff, "powerup", "你已经在运功中了。\n"}
      ],
      costs: %{neili: 100},
      effects: [
        {:buff, "powerup",
         %{
           attack: {:div, {:skill, "zhenyue-jue"}, 3},
           defense: {:div, {:skill, "zhenyue-jue"}, 3}
         }}
      ],
      busy: {:if_fighting, {:random, 1, 3}},
      duration: {:skill, "zhenyue-jue"},
      expire_message: "你的镇岳诀运行完毕，将内力收回丹田。\n",
      message: "$N暗自凝神，运起镇岳诀，顿觉气脉悠长，力量源源不绝。\n"
    }
end
