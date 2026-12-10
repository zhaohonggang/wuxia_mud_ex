defmodule Kantele.Character.FanliangyiEventTest do
  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kalevala.Character
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.Character.Combat
  alias Kantele.Character.FanliangyiEvent

  @array_key "array/fanliangyi-dao"

  defp base_conn(opts \\ []) do
    stats =
      %Stats{
        skills: Keyword.get(opts, :skills, %{"fanliangyi-dao" => 30}),
        mapped: Keyword.get(opts, :mapped, %{"blade" => "fanliangyi-dao"})
      }

    vitals =
      %Vitals{
        max_neili: Keyword.get(opts, :max_neili, 100)
      }

    equipped =
      if Keyword.get(opts, :wield_blade, true) do
        %{weapon: %{skill_type: "blade"}}
      else
        %{}
      end

    combat =
      %Combat{
        equipped: equipped,
        buffs: Keyword.get(opts, :buffs, [])
      }

    meta =
      %PlayerMeta{
        stats: stats,
        vitals: vitals,
        combat: combat
      }

    %Conn{
      character: %Character{
        id: "player:test",
        name: "测试者",
        pid: self(),
        room_id: "city:wumiao",
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: []
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: text} -> [IO.iodata_to_binary(text)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp event_data(leader_name \\ "队长", n \\ 5) do
    %{
      leader: %{name: leader_name},
      n: n
    }
  end

  describe "array/2" do
    test "条件全满足：成功加入刀阵，获得临时加成并显示成功文案" do
      conn0 = base_conn()

      conn1 = FanliangyiEvent.array(conn0, %Kalevala.Event{
        from_pid: self(),
        topic: "fanliangyi-dao/array",
        data: event_data()
      })

      text = output_text(conn1)
      assert text =~ "[反两仪刀阵]"
      assert text =~ "站定两仪方位"

      updated = conn1.private.update_character || conn1.character
      combat = updated.meta.combat
      assert Combat.buff_active?(combat, @array_key) == true
    end

    test "反两仪刀法等级不足：拒绝并给出提示" do
      conn0 = base_conn(skills: %{"fanliangyi-dao" => 29})

      conn1 = FanliangyiEvent.array(conn0, %Kalevala.Event{
        from_pid: self(),
        topic: "fanliangyi-dao/array",
        data: event_data()
      })

      text = output_text(conn1)
      assert text =~ "等级不足"
      assert text =~ "无法加入刀阵"

      # 战斗状态不应被更改
      updated = conn1.private.update_character || conn1.character
      assert Combat.buff_active?(updated.meta.combat, @array_key) != true
    end

    test "刀法未映射到反两仪刀法：拒绝并给出提示" do
      conn0 = base_conn(mapped: %{"blade" => "huashan-jian"})

      conn1 = FanliangyiEvent.array(conn0, %Kalevala.Event{
        from_pid: self(),
        topic: "fanliangyi-dao/array",
        data: event_data()
      })

      text = output_text(conn1)
      assert text =~ "未将刀法映射到反两仪刀法"
    end

    test "未持刀：拒绝并给出提示" do
      conn0 = base_conn(wield_blade: false)

      conn1 = FanliangyiEvent.array(conn0, %Kalevala.Event{
        from_pid: self(),
        topic: "fanliangyi-dao/array",
        data: event_data()
      })

      text = output_text(conn1)
      assert text =~ "没有持刀"
    end

    test "内力上限不足：拒绝并给出提示" do
      conn0 = base_conn(max_neili: 49)

      conn1 = FanliangyiEvent.array(conn0, %Kalevala.Event{
        from_pid: self(),
        topic: "fanliangyi-dao/array",
        data: event_data()
      })

      text = output_text(conn1)
      assert text =~ "内力上限不足"
    end

    test "已在刀阵中：拒绝并给出提示" do
      buff = %Combat.Buff{key: @array_key, applies: %{attack: 5, defense: 5, damage: 5, armor: 5}}
      conn0 = base_conn(buffs: [buff])

      conn1 = FanliangyiEvent.array(conn0, %Kalevala.Event{
        from_pid: self(),
        topic: "fanliangyi-dao/array",
        data: event_data()
      })

      text = output_text(conn1)
      assert text =~ "已经在刀阵中了"
    end
  end
end
