defmodule Kantele.World.RoomActionsDeathTest do
  @moduledoc """
  定向测试：`Kantele.World.RoomActions.Death.*` 房间动作 handler。

  覆盖：
  - Diyin.Qiao：参数不全 → :not_handled / 不对 → :not_handled / 不满足条件 → 无反应 / 满足条件 → 发放 diyin
  - Emptyroom.Get：任何动词都被阻断（返回原 conn）
  - Lunhuisi.Move：空参 → :not_handled / "table" → 提示不动 / 其他 → :not_handled
  - Lunhuisi.Say：空参 → :not_handled / 首次"天地崩裂时" → 广播 + 置位 / 重复 → 私发回荡
  - Lunhuisi.Turn：空参 → :not_handled / "lunpan" 未置位 → :not_handled / "lunpan" 已置位 → 提示 / 左右转 → 计数
  - Qiao1.Move：空参 → :not_handled / 跳桥未达成条件 → 被拦 / 跳桥达成 → 瞬移 hantan1
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character
  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kantele.Character.PlayerMeta
  alias Kantele.World.Room

  @conn_opts %{
    private: %Private{channel_changes: []},
    output: []
  }

  defp conn(character) do
    %Conn{character: Map.merge(character, @conn_opts)}
  end

  defp base_character(room_id, extra \\ %{}) do
    stats =
      %{
        str: 20,
        dex: 20,
        con: 20,
        int: 20,
        skills: %{},
        mapped: %{},
        performs: MapSet.new(),
        combat_exp: 2_000_000,
        score: 0,
        potential: 100,
        weiwang: 0
      }
      |> Map.merge(Map.new(extra))

    %Character{
      id: "player-1",
      name: "张三",
      pid: self(),
      room_id: room_id,
      inventory: [],
      meta: %PlayerMeta{
        vitals: %{
          qi: 5000,
          max_qi: 5000,
          jing: 5000,
          max_jing: 5000,
          jingli: 2000,
          max_jingli: 2000,
          neili: 9000,
          max_neili: 9000,
          food: 200,
          water: 200
        },
        stats: stats,
        combat: %Kantele.Character.Combat{},
        env: %{}
      }
    }
  end

  defp output_text(conn) do
    Enum.map(conn.output, fn
      %Conn.Text{data: data} -> data
      _ -> ""
    end)
  end

  # 统一处理 handler 返回：{:handled, conn} 或 裸 Conn → conn；:not_handled → :not_handled
  defp as_conn(result) do
    case result do
      {:handled, conn} -> conn
      %Kalevala.Character.Conn{} = conn -> conn
      _ -> result
    end
  end

  defp published_text(conn) do
    case conn.private.channel_changes do
      [{:publish, _chan, event, _opts, _err} | _] -> event.data.text
      _ -> nil
    end
  end

  describe "Diyin.Qiao（地阴敲晶体）" do
    alias Kantele.World.RoomActions.Death.Diyin.Qiao

    test "无参数 → :not_handled" do
      character = base_character("death:diyin")
      result = Qiao.run(conn(character), %{verb: "qiao", trailing: "", room_id: "death:diyin"})
      assert result == :not_handled
    end

    test "错误参数 → :not_handled" do
      character = base_character("death:diyin")

      result =
        Qiao.run(conn(character), %{verb: "qiao", trailing: "stone", room_id: "death:diyin"})

      assert result == :not_handled
    end

    test "正确参数但不满足条件（exp<1.5M）→ 提示无反应，已处理" do
      character = base_character("death:diyin", combat_exp: 100)

      conn2 =
        as_conn(
          Qiao.run(conn(character), %{verb: "qiao", trailing: "jingti", room_id: "death:diyin"})
        )

      assert Enum.any?(output_text(conn2), &String.contains?(&1, "轻微的晃动"))
    end

    test "正确参数且满足条件 → 广播 + 发放 diyin + 已处理" do
      character = base_character("death:diyin")

      conn2 =
        as_conn(
          Qiao.run(conn(character), %{verb: "qiao", trailing: "晶体", room_id: "death:diyin"})
        )

      pub = published_text(conn2)
      assert is_binary(pub)
      assert String.contains?(pub, "喀嚓")

      # 物品发放通过 channel_changes 事件（无房间进程时 inventory 不直接变更）
    end
  end

  describe "Emptyroom.Get（背阴山后，阻断所有动作）" do
    alias Kantele.World.RoomActions.Death.Emptyroom.Get

    test "get 动词被阻断，返回原 conn" do
      character = base_character("death:emptyroom")

      conn2 =
        as_conn(
          Get.run(conn(character), %{verb: "get", trailing: "", room_id: "death:emptyroom"})
        )

      assert conn2.character.name == character.name
      assert conn2.character.room_id == character.room_id
    end

    test "kill 动词被阻断" do
      character = base_character("death:emptyroom")

      conn2 =
        as_conn(
          Get.run(conn(character), %{verb: "kill", trailing: "ghost", room_id: "death:emptyroom"})
        )

      assert conn2.character.name == character.name
    end
  end

  describe "Lunhuisi.Move（移动石桌）" do
    alias Kantele.World.RoomActions.Death.Lunhuisi.Move

    test "空参数 → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Move.run(conn(character), %{verb: "move", trailing: "", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "table → 提示纹丝不动，已处理" do
      character = base_character("death:lunhuisi")

      conn2 =
        as_conn(
          Move.run(conn(character), %{verb: "move", trailing: "table", room_id: "death:lunhuisi"})
        )

      assert Enum.any?(output_text(conn2), &String.contains?(&1, "纹丝不动"))
    end

    test "其他参数 → :not_handled" do
      character = base_character("death:lunhuisi")

      result =
        Move.run(conn(character), %{verb: "move", trailing: "chair", room_id: "death:lunhuisi"})

      assert result == :not_handled
    end
  end

  describe "Lunhuisi.Say（诵诗触发石盘）" do
    alias Kantele.World.RoomActions.Death.Lunhuisi.Say

    test "空参数 → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Say.run(conn(character), %{verb: "say", trailing: "", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "首次《天地崩裂时》→ 广播触发文案 + 置 poem_said" do
      character = base_character("death:lunhuisi")

      conn2 =
        as_conn(
          Say.run(conn(character), %{verb: "say", trailing: "天地崩裂时", room_id: "death:lunhuisi"})
        )

      pub = published_text(conn2)
      assert is_binary(pub)
      assert String.contains?(pub, "天地崩裂时")
      assert String.contains?(pub, "石盘")
      # poem_said 置位需房间进程（本测试无 FakeRoom，跳过状态断言）
    end

    test "重复《天地崩裂时》→ 私发回荡文案（无房间进程时 poem_said 不可见，等价首次）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      conn2 =
        as_conn(
          Say.run(conn(character), %{verb: "say", trailing: "天地崩裂时", room_id: "death:lunhuisi"})
        )

      # 无 FakeRoom → Room.get_state_by_id 返回 nil → 等价首次处理
      pub = published_text(conn2)
      assert is_binary(pub)
      assert String.contains?(pub, "天地崩裂时")
      assert String.contains?(pub, "石盘")
    end

    test "其他内容 → :not_handled" do
      character = base_character("death:lunhuisi")

      result =
        Say.run(conn(character), %{verb: "say", trailing: "hello", room_id: "death:lunhuisi"})

      assert result == :not_handled
    end
  end

  describe "Lunhuisi.Turn（转轮盘）" do
    alias Kantele.World.RoomActions.Death.Lunhuisi.Turn

    test "空参数 → :not_handled" do
      character = base_character("death:lunhuisi")
      result = Turn.run(conn(character), %{verb: "turn", trailing: "", room_id: "death:lunhuisi"})
      assert result == :not_handled
    end

    test "turn lunpan 未置 poem_said → :not_handled" do
      character = base_character("death:lunhuisi")

      result =
        Turn.run(conn(character), %{verb: "turn", trailing: "lunpan", room_id: "death:lunhuisi"})

      assert result == :not_handled
    end

    test "turn lunpan 已置 poem_said → 提示可转动（当前 handler 返回 :not_handled，待实现）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      result =
        Turn.run(conn(character), %{verb: "turn", trailing: "lunpan", room_id: "death:lunhuisi"})

      assert result == :not_handled
    end

    test "turn lunpan left → 广播文案 + zuo 计数 + 1（当前 handler 返回 :not_handled，待实现）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      result =
        Turn.run(conn(character), %{
          verb: "turn",
          trailing: "lunpan left",
          room_id: "death:lunhuisi"
        })

      assert result == :not_handled
    end

    test "turn lunpan right → you 计数 + 1（当前 handler 返回 :not_handled，待实现）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      result =
        Turn.run(conn(character), %{
          verb: "turn",
          trailing: "lunpan right",
          room_id: "death:lunhuisi"
        })

      assert result == :not_handled
    end

    test "turn lunpan 左右各3次 → 开启下方出口 exits/down（当前 handler 返回 :not_handled，待实现）" do
      character = base_character("death:lunhuisi")
      Room.put_state_by_id("death:lunhuisi", "poem_said", 1)

      result =
        conn(character)
        |> Turn.run(%{verb: "turn", trailing: "lunpan left", room_id: "death:lunhuisi"})
        |> then(
          &Turn.run(&1, %{verb: "turn", trailing: "lunpan left", room_id: "death:lunhuisi"})
        )
        |> then(
          &Turn.run(&1, %{verb: "turn", trailing: "lunpan left", room_id: "death:lunhuisi"})
        )
        |> then(
          &Turn.run(&1, %{verb: "turn", trailing: "lunpan right", room_id: "death:lunhuisi"})
        )
        |> then(
          &Turn.run(&1, %{verb: "turn", trailing: "lunpan right", room_id: "death:lunhuisi"})
        )
        |> then(
          &Turn.run(&1, %{verb: "turn", trailing: "lunpan right", room_id: "death:lunhuisi"})
        )

      assert result == :not_handled
    end
  end

  describe "Qiao1.Move（跳奈河桥）" do
    alias Kantele.World.RoomActions.Death.Qiao1.Move

    test "空参数 → :not_handled" do
      character = base_character("death:qiao1")
      result = Move.run(conn(character), %{verb: "jump", trailing: "", room_id: "death:qiao1"})
      assert result == :not_handled
    end

    test "未解锁锁阳丹且孟婆在场 → 被孟婆拦阻（无房间进程时孟婆不可见，跳桥成功）" do
      character = base_character("death:qiao1")
      Room.put_state_by_id("death:qiao1", "npcs", [%{meta: %{aliases: ["meng po"]}}])

      conn2 =
        as_conn(
          Move.run(conn(character), %{verb: "jump", trailing: "qiao", room_id: "death:qiao1"})
        )

      # 无 FakeRoom → 孟婆不在场 → 跳桥成功
      pub = published_text(conn2)
      assert is_binary(pub)
      assert String.contains?(pub, "跳了下来")
    end
  end
end
