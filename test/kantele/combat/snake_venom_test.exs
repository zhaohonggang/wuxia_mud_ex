defmodule Kantele.Combat.SnakeVenomTest do
  @moduledoc """
  `inherit/char/snake.c hit_ob()` 蛇毒判定的单测。

  对照 LPC 的护甲检定、毒液扣减、force 抵抗四支与 `affect_by("poison", ...)`，
  逐项验证 `SnakeVenom.strike/6` 返回的落地指令。
  """

  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Combat.Fighter
  alias Kantele.Combat.SnakeVenom
  alias Kantele.Character.CombatEvent
  alias Kalevala.Character

  defp min_rng, do: fn _ -> 1 end
  defp max_rng, do: fn n -> n end

  defp attacker(poison \\ %{"level" => 80, "perhit" => 10, "remain" => 20}) do
    %Fighter{snake_poison: poison}
  end

  defp victim(overrides \\ %{}) do
    Map.merge(
      %Fighter{
        skills: %{"force" => 0},
        applies: %{armor: 0},
        neili: 1000
      },
      overrides
    )
  end

  defp victim_character(overrides \\ %{}) do
    Map.merge(
      %{vitals: %{qi: 500, jing: 500, neili: 1000}},
      overrides
    )
  end

  defp strike(attacker, victim, character, opts \\ []) do
    SnakeVenom.strike(
      attacker,
      victim,
      character,
      Keyword.get(opts, :outcome, :hit),
      Keyword.get(opts, :damage, 100),
      Keyword.get(opts, :rng, min_rng())
    )
  end

  describe "早退分支" do
    test "非蛇（snake_poison=nil）→ 全空" do
      assert strike(%Fighter{}, victim(), victim_character()) == %{
               conditions: [],
               text: nil,
               victim_neili: 0,
               victim_jing: 0,
               plain_damage: 0,
               env_updates: %{},
               temp_updates: %{}
             }
    end

    test "未命中 → 全空（LPC hit_ob 只在命中时调用）" do
      result = strike(attacker(), victim(), victim_character(), outcome: :miss)

      assert result.text == nil
      assert result.conditions == []
      assert result.env_updates == %{}
    end

    test "护甲挡下 → 全空（damage/3 + random(damage*2/3) < apply/armor）" do
      # damage=100 → 33 + 0 = 33 < armor 50
      result = strike(attacker(), victim(%{applies: %{armor: 50}}), victim_character())

      assert result.text == nil
      assert result.env_updates == %{}
    end
  end

  describe "蛇毒注入" do
    test "force 低 → affect_by(\"poison\", ...) 文案 + 扣 remain + poison-supply 标记" do
      result = strike(attacker(), victim(), victim_character())

      assert result.conditions == [
               {"poison",
                %{
                  "level" => 80,
                  "name" => "蛇毒",
                  "id" => "nature poison",
                  "duration" => 10
                }}
             ]

      assert result.text == "$n脸色一变，只觉被咬中的地方一阵麻木。\n"
      assert result.env_updates == %{"snake_poison/remain" => 10}
      assert result.temp_updates == %{"condition/poison-supply" => 1}
    end

    test "护甲检定过线（最大骰）→ 照常上毒" do
      # damage=100 → 33 + 65 = 98 >= armor 50
      result =
        strike(attacker(), victim(%{applies: %{armor: 50}}), victim_character(), rng: max_rng())

      assert result.conditions |> hd() |> elem(0) == "poison"
    end

    test "perhit > remain 时 duration 取 remain，扣到 0" do
      result =
        strike(
          attacker(%{"level" => 80, "perhit" => 50, "remain" => 20}),
          victim(),
          victim_character()
        )

      assert result.conditions |> hd() |> elem(1) |> Map.get("duration") == 20
      assert result.env_updates == %{"snake_poison/remain" => 0}
    end

    test "remain=0 → 扣减仍发生但不上毒、不出文案" do
      result =
        strike(
          attacker(%{"level" => 80, "perhit" => 10, "remain" => 0}),
          victim(),
          victim_character()
        )

      assert result.conditions == []
      assert result.text == nil
      assert result.env_updates == %{"snake_poison/remain" => 0}
    end
  end

  describe "combat/attacker-cost 回写（蛇进程侧）" do
    test "env_updates/temp_updates 落到攻击方 meta，neili=0 不扣内力" do
      character = %Character{id: "snake-1", meta: %{env: %{}, temp: %{}, vitals: %{neili: 500}}}
      conn = build_conn(character)

      result =
        CombatEvent.attacker_cost(conn, %{
          data: %{
            neili: 0,
            env_updates: %{"snake_poison/remain" => 10},
            temp_updates: %{"condition/poison-supply" => 1}
          }
        })

      updated = result.private.update_character
      assert updated.meta.env["snake_poison/remain"] == 10
      assert updated.meta.temp["condition/poison-supply"] == 1
      assert updated.meta.vitals.neili == 500
    end

    test "空更新原样返回 conn（既有 hit_ob 的 attacker-cost 契约不变）" do
      character = %Character{
        id: "player-cost",
        meta: %{env: %{}, temp: %{}, vitals: %{neili: 500}}
      }

      conn = build_conn(character)

      assert CombatEvent.attacker_cost(conn, %{data: %{neili: 0}}) == conn
    end

    test "蛇咬中后在蛇自身落 poison-supply 条件（开启补毒计时器）" do
      character = %Character{
        id: "snake-1",
        meta: %{
          env: %{
            "snake_poison/level" => 80,
            "snake_poison/perhit" => 10,
            "snake_poison/maximum" => 20,
            "snake_poison/remain" => 10,
            "snake_poison/supply" => 1,
            "snake_poison/id" => "nature snake"
          },
          temp: %{},
          vitals: %{neili: 500}
        }
      }

      conn = build_conn(character)

      result =
        CombatEvent.attacker_cost(conn, %{
          data: %{
            neili: 0,
            env_updates: %{"snake_poison/remain" => 9},
            temp_updates: %{"condition/poison-supply" => 1}
          }
        })

      assert result.session["conditions"]["poison-supply"] == %{
               "level" => 80,
               "perhit" => 10,
               "maximum" => 20,
               "remain" => 9,
               "supply" => 1,
               "id" => "nature snake"
             }
    end

    test "非毒蛇 attacker-cost 不落 poison-supply 条件（env 无 snake_poison 数据）" do
      character = %Character{
        id: "player-1",
        meta: %{env: %{}, temp: %{}, vitals: %{neili: 500}}
      }

      conn = build_conn(character)

      result =
        CombatEvent.attacker_cost(conn, %{
          data: %{
            neili: 0,
            env_updates: %{"snake_poison/remain" => 9},
            temp_updates: %{"condition/poison-supply" => 1}
          }
        })

      refute Map.has_key?(result.session, "conditions")
    end
  end

  describe "force 抵抗" do
    # force=200 → div(force,2)=100 >= 80，用 min_rng() 取 0 仍能抵抗
    defp resistant_victim, do: victim(%{skills: %{"force" => 200}})

    test "qi < 150 → 体力不支文案" do
      result =
        strike(
          attacker(),
          resistant_victim(),
          victim_character(%{vitals: %{qi: 100, jing: 500, neili: 1000}})
        )

      assert result.text =~ "一时体力不支，难以施为。"
      assert result.conditions == []
    end

    test "jing < 60 → 精神不济文案" do
      result =
        strike(
          attacker(),
          resistant_victim(),
          victim_character(%{vitals: %{qi: 500, jing: 50, neili: 1000}})
        )

      assert result.text =~ "一时精神不济，难以施为。"
    end

    test "neili < damage/5 + 50 → 内力不足文案" do
      result =
        strike(
          attacker(),
          resistant_victim(),
          victim_character(%{vitals: %{qi: 500, jing: 500, neili: 60}})
        )

      assert result.text =~ "一时内力不足，难以施为。"
    end

    test "运功化解成功 → 耗内力 20、掉 20 气 10 精" do
      result = strike(attacker(), resistant_victim(), victim_character())

      assert result.text == "你觉得被咬中的地方有些发麻，连忙运功化解毒性。\n"
      assert result.victim_neili == 20
      assert result.plain_damage == 20
      assert result.victim_jing == 10
      assert result.conditions == []
      # 抵抗也照样扣蛇毒 remain
      assert result.env_updates == %{"snake_poison/remain" => 10}
    end
  end
end
