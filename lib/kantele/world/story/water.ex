defmodule Kantele.World.Story.Water do
  @moduledoc """
  story:water 水灾——黄河决口，河伯遣书（LPC water.c）

  与旧版「简化赠礼版」的区别：

  - 旧版误掉 `gift/int2`，LPC 本**不赠物品**，已删除。
  - **选人**（LPC `select_character`）：`environment` 存在 ∧ `outdoors` ∧ `!story/water`
    （ex 中 `outdoors` 与 `!doing` 不单独建模，近似为有房间+未持标记）。
  - **效果**（LPC `random_gift` 双分支）：
    - `gift/water 或 random(5)` → 满血满精（6 项：jing/max_jing、jingli/max_jingli、
      qi/max_qi、neili/max_neili、food=str*10+100、water=str*10+100）
    - 外层 else → `int+1` 且 `gift/water+1`
  """

  @behaviour Kantele.World.Story.Behaviour

  alias Kantele.World.Story.{Gift, Lines, PlayerEffect}

  @attr :int
  @mark "gift/water"

  @impl true
  def init_state() do
    case Gift.random_player(&eligible?/1) do
      nil ->
        %{skip: true}

      player ->
        %{
          name: player.name,
          id: player.id,
          room_id: player.room_id,
          str: str(player),
          vitals: vitals(player),
          marks: marks(player)
        }
    end
  end

  @impl true
  def prompt(), do: "{color foreground=\"red\"}【天灾人祸】{/color}"

  @impl true
  def step(_index, %{skip: true} = inner), do: {:done, inner}

  def step(index, inner) do
    lines = [
      "红孩儿：菩萨！大事不好了！唐僧他们又惹祸了。",
      "观音：哦？他们现在应该在五庄观，出了什么事？",
      "红孩儿：他…他们在五庄观里偷吃了镇元大仙的人参果！",
      "观音：啊！有这等事？真是岂有此理！",
      "红孩儿：他…他们还掀翻了镇元大仙的人参果树！",
      "观音：我不要活啦！你下次汇报工作的时候能否把重要的事情排在前面？",
      "红孩儿：哦。",
      "观音：不必担心，只要我这圣水一落地，枯木也可以回春。",
      "「滴答」",
      {:action, fn -> grant(inner) end}
    ]

    Lines.step_lines(lines, index, inner)
  end

  # LPC random_gift：
  #     if (query("gift/water", ob) || random(5)) {
  #         ob->set("jing", ob->query("max_jing"));
  #         ob->set("eff_jing", ob->query("max_jing"));
  #         ob->set("max_jing", ob->query("max_jing"));
  #         ob->set("jingli", ob->query("max_jingli"));
  #         ob->set("eff_jingli", ob->query("max_jingli"));
  #         ob->set("max_jingli", ob->query("max_jingli"));
  #         ob->set("qi", ob->query("max_qi"));
  #         ob->set("eff_qi", ob->query("max_qi"));
  #         ob->set("max_qi", ob->query("max_qi"));
  #         ob->set("neili", ob->query("max_neili"));
  #         ob->set("food", ob->query_max_food());
  #         ob->set("water", ob->query_max_water());
  #     } else {
  #         ob->add("int", 1);
  #         ob->add("gift/water", 1);
  #     }
  defp grant(inner) do
    {effects, text} = outcome(inner)

    case PlayerEffect.find_player(inner[:id]) do
      nil ->
        nil

      _player ->
        if effects != [] do
          PlayerEffect.dispatch(inner[:id], effects)
        end

        text
    end
  end

  @doc false
  def outcome(inner, rng \\ &:rand.uniform/1) do
    marks = Map.get(inner, :marks) || %{}
    already = marked?(marks, @mark)
    name = inner[:name]

    cond do
      # 外层：gift/water 或 random(5) 为真
      already or random_truthy?(rng, 5) ->
        # 满血满精：6 项同置
        max_food = max_water = to_int(inner[:str]) * 10 + 100

        vitals =
          Map.get(inner, :vitals) ||
            %{
              max_jing: 120,
              max_jingli: 0,
              max_qi: 150,
              max_neili: 200
            }

        {
          [
            {:set_vitals,
             %{
               jing: Map.get(vitals, :max_jing, 120),
               max_jing: Map.get(vitals, :max_jing, 120),
               jingli: Map.get(vitals, :max_jingli, 0),
               max_jingli: Map.get(vitals, :max_jingli, 0),
               qi: Map.get(vitals, :max_qi, 150),
               max_qi: Map.get(vitals, :max_qi, 150),
               neili: Map.get(vitals, :max_neili, 200),
               food: max_food,
               water: max_water
             }}
          ],
          "{color foreground=\"white\"}只见#{name}全身白芒闪耀，神采奕奕。{/color}"
        }

      true ->
        # 外层 else：int+1 + gift/water+1
        {
          [{:add, @attr, 1}, {:set_mark, @mark, 1}],
          "{color foreground=\"cyan\"}霎那间#{name}全身被紫芒笼罩，灵台间光华闪烁，如获重生。{/color}"
        }
    end
  end

  # ---- LPC select_character 的 Ex 等价（作用于 Presence 的裁剪快照）----

  @doc false
  def eligible?(player) do
    # LPC select_character：environment 存在 ∧ outdoors ∧ !doing。
    # ex 中 outdoors/doing 不单独建模，近似为有房间。
    # 不查 story/water（该标记由效果层 set，select_character 不查）。
    is_binary(player.room_id)
  end

  defp str(player) do
    stats = Map.get(Map.get(player, :meta) || %{}, :stats) || %{}
    to_int(Map.get(stats, :str))
  end

  defp vitals(player) do
    Map.get(Map.get(player, :meta) || %{}, :vitals) || %{}
  end

  # random(5) 为真：LPC random(5) 返回 0..4，非零为真；ex :rand.uniform(5) 返回 1..5，
  # 1 对应 LPC 的 0（假），非 1 对应真。
  defp random_truthy?(rng, n) when is_integer(n) and n > 0 do
    rng.(n) != 1
  end

  defp random_truthy?(_rng, 0), do: false

  defp marked?(marks, key) do
    Map.get(marks, key) not in [nil, 0, false]
  end

  defp marks(player) do
    Map.get(Map.get(player, :meta) || %{}, :marks) || %{}
  end

  defp to_int(n) when is_integer(n), do: n
  defp to_int(n) when is_float(n), do: trunc(n)

  defp to_int(n) when is_binary(n) do
    case Integer.parse(n) do
      {int, _} -> int
      :error -> 0
    end
  end

  defp to_int(_), do: 0
end
