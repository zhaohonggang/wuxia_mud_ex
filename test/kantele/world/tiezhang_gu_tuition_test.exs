defmodule Kantele.World.TiezhangGuTuitionTest do
  @moduledoc """
  UG-05 GAP #925 集成测试：顾炎武 `recognize_apprentice` 学费链
  （LPC `d/tiezhang/npc/gu.c:89-107`）经 `skills/teach` 真正投出
  `trap/effect`（删/写 `temp/mark/顾`、成功时按档位扣铜钱），并把学费不足
  文案随授艺回执送出。
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.{SkillsEvent, Stats, Vitals}
  alias Kantele.World.Loader

  setup_all do
    world = Loader.load()
    zone = Enum.find(world.zones, &(&1.id == "tiezhang"))
    %{gu: Map.get(zone.characters || %{}, :gu)}
  end

  defp teacher_conn(gu) do
    %Conn{
      character: gu,
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  test "学费不足：trap/effect 删 temp/mark/顾 + 回执提示一两白银，仍正常授艺", %{gu: gu} do
    SkillsEvent.teach(teacher_conn(gu), %Event{
      topic: "skills/teach",
      data: %{
        skill: "literate",
        times: 1,
        student_stats: %Stats{
          int: 20,
          potential: 100,
          learned_points: 0,
          skills: %{"literate" => 30}
        },
        student_vitals: %Vitals{jing: 100, max_jing: 100, qi: 100, max_qi: 100},
        student_coins: 99,
        reply_to: self()
      }
    })

    assert_receive %Event{
                     topic: "trap/effect",
                     data: %{effects: [{:delete_temp, "mark/顾"}]}
                   }

    assert_receive %Event{
                     topic: "skills/learn-result",
                     data: %{failure_message: message}
                   }

    assert message =~ "你现在的学费是每次一两白银，请备好零钱。\n"

    assert_receive %Event{
                     topic: "skills/learn-result",
                     data: %{skill: "literate"}
                   }
  end

  test "学费足够：trap/effect 先删标记、扣 100 文，再写回 temp/mark/顾", %{gu: gu} do
    SkillsEvent.teach(teacher_conn(gu), %Event{
      topic: "skills/teach",
      data: %{
        skill: "literate",
        times: 1,
        student_stats: %Stats{
          int: 20,
          potential: 100,
          learned_points: 0,
          skills: %{"literate" => 30}
        },
        student_vitals: %Vitals{jing: 100, max_jing: 100, qi: 100, max_qi: 100},
        student_coins: 100,
        reply_to: self()
      }
    })

    assert_receive %Event{
                     topic: "trap/effect",
                     data: %{
                       effects: [
                         {:delete_temp, "mark/顾"},
                         {:pay_coins, 100},
                         {:set_temp, "mark/顾", 1}
                       ]
                     }
                   }

    assert_receive %Event{
                     topic: "skills/learn-result",
                     data: %{failure_message: message}
                   }

    refute message =~ "学费"
  end
end
