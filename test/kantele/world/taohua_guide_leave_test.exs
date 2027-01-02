defmodule Kantele.World.TaohuaGuideLeaveTest do
  @moduledoc """
  UG-05 #911 桃花岛「带路 / 离岛 / 桃花迷阵」定向测试。
  
  LPC 依据：
    * `kungfu/class/taohua/feng.c:167-188` `ask_learn`（`can_learn/huang/count` 门 + 带人过阵）
    * `kungfu/class/taohua/feng.c:199-240` `ask_me`（门派/师父/detach/betrayer 四门 + 带人过阵）
    * `kungfu/class/taohua/huang.c:839-858` `ask_leave`（桃花岛弟子拒绝 / 其余送海边）
    * `d/taohua/tao0.c` `valid_leave`（桃花迷阵：弟子/奇门五行>=150 一步出阵，否则 30 步 + 每步气伤）
  """

  use ExUnit.Case, async: true

  alias Kalevala.Character.Conn
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.InquiryHandlers.TaohuaGuide
  alias Kantele.World.InquiryHandlers.TaohuaLeave
  alias Kantele.World.Loader
  alias Kantele.World.Trap.TaohuaMaze

  setup_all do
    %{world: Kantele.World.TestWorld.load()}
  end

  defp character(world, alias_key) do
    Enum.find(world.characters, fn c ->
      Enum.any?(c.meta.aliases || [], &(&1 == alias_key))
    end)
  end

  defp room(world, room_key) do
    Enum.find(world.rooms, fn r -> r.key == room_key end) ||
      Enum.find(world.rooms, fn r -> String.ends_with?(r.id || "", ":" <> room_key) end)
  end

  describe "UCL 数据落位" do
    test "冯默风 学艺=ask_learn / 投师·拜师=ask_me 走 taohua_guide", %{world: world} do
      feng = character(world, "taohua_feng")
      inquiries = feng.meta.inquiries

      assert %{"kind" => "taohua_guide", "profile" => "ask_learn"} = inquiries["学艺"]
      assert %{"kind" => "taohua_guide", "profile" => "ask_me"} = inquiries["投师"]
      assert %{"kind" => "taohua_guide", "profile" => "ask_me"} = inquiries["拜师"]
      assert inquiries["学艺"]["target_room"] == "taohua:damen"
      assert inquiries["学艺"]["startroom"] == "taohua:tao_in"
    end

    test "黄药师 离岛 走 taohua_leave 且目标为 haitan", %{world: world} do
      huang = character(world, "taohua_huang")
      leave = huang.meta.inquiries["离岛"]

      assert %{"kind" => "taohua_leave"} = leave
      assert leave["target_room"] == "taohua:haitan"
      assert leave["family"] == "桃花岛"
    end

    test "桃花迷阵 tao0 带 taohua_maze valid_leave", %{world: world} do
      tao0 = room(world, "tao0")
      assert tao0, "tao0 房间应存在"

      vetoes = Map.get(tao0, :exit_vetoes) || []
      conditions = Enum.map(vetoes, &Map.get(&1, :condition))
      assert Enum.any?(conditions, &(is_binary(&1) and String.contains?(&1, "taohua_maze(")))
    end
  end

  describe "桃花迷阵 TaohuaMaze.evaluate" do
    test "桃花岛弟子 north 一步出阵到 tao_in" do
      assert {:block, msg, effects} = TaohuaMaze.evaluate(%{}, "north", "桃花岛", 0)
      assert msg =~ "走出了桃花迷阵"
      assert {:force_move, "taohua:tao_in"} in effects
      # 弟子不吃伤害
      refute Enum.any?(effects, &match?({:damage, _, _}, &1))
    end

    test "奇门五行 >= 150 一步出阵" do
      assert {:block, msg, effects} = TaohuaMaze.evaluate(%{}, "north", "丐帮", 150)
      assert msg =~ "走出了桃花迷阵"
      assert {:force_move, "taohua:tao_in"} in effects
      refute Enum.any?(effects, &match?({:damage, _, _}, &1))
    end

    test "奇门五行 149 仍按 30 步且吃气伤" do
      assert {:allow, effects} = TaohuaMaze.evaluate(%{}, "north", "丐帮", 149)
      assert {:damage, :qi, 15} in effects
      assert {:wound, :qi, 15} in effects
      assert {:set_temp, "taohua/steps", 1} in effects
    end

    test "非桃花岛 north 逐步累计，29 步时再走一步出阵" do
      assert {:allow, effects} = TaohuaMaze.evaluate(%{"taohua/steps" => 28}, "north", "丐帮", 0)
      assert {:set_temp, "taohua/steps", 29} in effects

      assert {:block, msg, effects} =
               TaohuaMaze.evaluate(%{"taohua/steps" => 29}, "north", "丐帮", 0)

      assert msg =~ "走出了桃花迷阵"
      assert {:force_move, "taohua:tao_in"} in effects
      assert {:delete_temp, "taohua/steps"} in effects
    end

    test "south 递减到 -30 从 tao_out 出阵" do
      assert {:block, msg, effects} =
               TaohuaMaze.evaluate(%{"taohua/steps" => -29}, "south", "丐帮", 0)

      assert msg =~ "走出了桃花迷阵"
      assert {:force_move, "taohua:tao_out"} in effects
    end

    test "east 只吃伤害、不改计数" do
      assert {:allow, effects} = TaohuaMaze.evaluate(%{}, "east", "丐帮", 0)
      assert {:damage, :qi, 15} in effects
      refute Enum.any?(effects, &match?({:set_temp, _, _}, &1))
    end

    test "up 等非迷阵方向完全不触发" do
      assert {:allow, []} = TaohuaMaze.evaluate(%{}, "up", "丐帮", 0)
    end
  end

  # ---- 处理器运行时（TaohuaGuide / TaohuaLeave）----

  describe "TaohuaGuide 运行时" do
    test "ask_learn 无 can_learn/huang/count → 只说拒绝语、不传送" do
      result = TaohuaGuide.run(conn(family: "丐帮"), guide_config("ask_learn"), guide_data())

      assert channel_texts(result) =~ "家师没跟我交代过这事"
      refute channel_texts(result) =~ "我带你过桃花阵"
      # 未传送：仍在原房间
      assert room_of(result) == "taohua:tao_in"
    end

    test "ask_learn 持标记 → 说带路台词并传送到 damen" do
      result =
        TaohuaGuide.run(
          conn(family: "丐帮", marks: %{"can_learn/huang/count" => 1}),
          guide_config("ask_learn"),
          guide_data()
        )

      assert channel_texts(result) =~ "我带你过桃花阵"
      assert room_of(result) == "taohua:damen"
    end

    test "ask_me 非桃花岛门派 → 拒绝" do
      result = TaohuaGuide.run(conn(family: "武当派"), guide_config("ask_me"), guide_data())
      assert channel_texts(result) =~ "阁下已有门派"
    end

    test "ask_me 桃花岛弟子且已有师父 → 拒绝" do
      result =
        TaohuaGuide.run(
          conn(family: %{name: "桃花岛", master_name: "冯默风"}),
          guide_config("ask_me"),
          guide_data()
        )

      assert channel_texts(result) =~ "你不是已经入了我们桃花岛吗"
    end

    test "ask_me 叛师记录 → 拒绝", %{} do
      # LPC 先判门派；叛师者已无门派，故 family=nil 才会落到 betrayer 分支。
      result =
        TaohuaGuide.run(
          conn(family: nil, env: %{betrayer: %{times: 1}}),
          guide_config("ask_me"),
          guide_data()
        )

      assert channel_texts(result) =~ "判师之人"
    end

    test "ask_me detach/桃花岛 记录 → 拒绝", %{} do
      result =
        TaohuaGuide.run(
          conn(family: nil, env: %{detach: %{"桃花岛" => 1}}),
          guide_config("ask_me"),
          guide_data()
        )

      assert channel_texts(result) =~ "当年你离开了桃花岛"
    end

    test "ask_me 无门派无记录 → 带路到 damen" do
      result = TaohuaGuide.run(conn(family: nil), guide_config("ask_me"), guide_data())
      assert channel_texts(result) =~ "你自己去找黄岛主"
      assert room_of(result) == "taohua:damen"
    end
  end

  describe "TaohuaLeave 运行时" do
    test "桃花岛弟子 → 怒斥、不传送" do
      result = TaohuaLeave.run(conn(family: "桃花岛"), leave_config(), leave_data())
      assert channel_texts(result) =~ "要离岛自己走到海边去"
      # 拒绝分支不传送：仍在原房间
      assert room_of(result) == "taohua:tao_in"
    end

    test "非桃花岛 → 送海边 haitan" do
      result = TaohuaLeave.run(conn(family: "丐帮"), leave_config(), leave_data())
      assert channel_texts(result) =~ "哑仆"
      assert room_of(result) == "taohua:haitan"
    end
  end

  # ---- 运行时辅助 ----

  defp conn(opts \\ []) do
    family = normalize_family(Keyword.get(opts, :family))
    env = Keyword.get(opts, :env, %{})
    marks = Keyword.get(opts, :marks, %{})

    meta = %PlayerMeta{
      vitals: %Vitals{qi: 80, max_qi: 100},
      stats: %Stats{combat_exp: 1_000_000, shen: 0, skills: %{}},
      family: family,
      env: env,
      marks: marks,
      temp: %{}
    }

    %Conn{
      character: %Kalevala.Character{
        id: "player:test",
        name: "测试玩家",
        room_id: "taohua:tao_in",
        attributes: %{},
        inventory: [],
        meta: meta
      },
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  # LPC `family/family_name` 在 ex 是 `%{name: ...}` map；测试传字符串时归一。
  defp normalize_family(nil), do: nil
  defp normalize_family(f) when is_binary(f), do: %{name: f}
  defp normalize_family(f) when is_map(f), do: f

  # Teleport.teleport/2 通过 put_character 暂存，读最新角色需看 private.update_character。
  defp room_of(conn) do
    (conn.private.update_character || conn.character).room_id
  end

  defp guide_config(profile) do
    %{
      "kind" => "taohua_guide",
      "profile" => profile,
      "target_room" => "taohua:damen",
      "startroom" => "taohua:tao_in",
      "vision_name" => "冯默风"
    }
  end

  defp guide_data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "taohua_feng",
      npc_name: "冯默风",
      npc_pid: self(),
      npc_room_id: "taohua:tao_in"
    }
  end

  defp leave_config do
    %{
      "kind" => "taohua_leave",
      "target_room" => "taohua:haitan",
      "vision_name" => "黄药师",
      "family" => "桃花岛"
    }
  end

  defp leave_data do
    %{
      asker_id: "player:test",
      asker_name: "测试玩家",
      npc_id: "taohua_huang",
      npc_name: "黄药师",
      npc_pid: self(),
      npc_room_id: "taohua:dating"
    }
  end

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end
end
