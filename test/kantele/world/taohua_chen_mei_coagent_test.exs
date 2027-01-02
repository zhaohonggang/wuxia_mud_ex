defmodule Kantele.World.TaohuaChenMeiCoagentTest do
  @moduledoc """
  UG-05 GAP #912 定向测试：陈玄风 / 梅超风 互救。
  
  LPC 依据：
  - `kungfu/class/taohua/chen.c:94-122` `accept_fight` / `accept_hit` / `kill_ob` 覆写
  - `kungfu/class/taohua/mei.c:110-138` 同上（对称）
  - `feature/coagent.c` `start_help` / `finish_help` 全部台词与 `yun powerup`
  """

  use ExUnit.Case, async: false

  alias Kalevala.Character.Conn
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.CoagentEvent
  alias Kantele.Character.NPCConfig
  alias Kantele.Character.NonPlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.Character.Vitals
  alias Kantele.World.Loader

  # UCL 字符串按项目惯例把换行写成字面量 \n（见 scripts/lpc_converter.py:_escape_set_string），
  # Loader 不做反转义，故这里断言的也是字面反斜杠 n。
  @black_wind "\\n$N大怒道：居然欺负到我们黑风双煞头上来了，死吧！\\n\\n"

  setup_all do
    world = Kantele.World.TestWorld.load()
    {:ok, world: world}
  end

  defp npc(world, alias_key) do
    Enum.find(world.characters, fn c ->
      Enum.any?(c.meta.aliases || [], &(&1 == alias_key))
    end)
  end

  describe "UCL 落位（clone_lib.ucl）" do
    test "陈玄风的 coagents 指向梅超风并带 help_msg", %{world: world} do
      chen = npc(world, "taohua_chen")
      assert chen, "找不到 taohua_chen"

      assert [entry] = chen.meta.coagents
      assert entry["id"] == "taohua_mei"
      assert entry["help_msg"] == @black_wind
    end

    test "梅超风的 coagents 指向陈玄风并带 help_msg", %{world: world} do
      mei = npc(world, "taohua_mei")
      assert mei, "找不到 taohua_mei"

      assert [entry] = mei.meta.coagents
      assert entry["id"] == "taohua_chen"
      assert entry["help_msg"] == @black_wind
    end

    test "accept_fight / accept_hit 落位（LPC chen.c:94-105、mei.c:110-121）", %{world: world} do
      for key <- ["taohua_chen", "taohua_mei"] do
        character = npc(world, key)
        engage = character.meta.engage

        # accept_fight: command("say 给我滚开！"); return 0;
        assert engage.fight.accept == false
        assert engage.fight.msg == "给我滚开！"

        # accept_hit: command("say 找死！"); kill_ob(me); return 1;
        assert engage.hit.accept == true
        assert engage.hit.msg == "找死！"
        assert engage.hit.retaliate == true
      end
    end
  end

  describe "notify_coagents 传递 help_msg" do
    test "mate 受击时把 help_msg 一并投递给帮手" do
      coagent_pid = self()
      :ets.insert(Kantele.Communication.Subscribers, {"characters:taohua_mei", coagent_pid, []})

      mate = %Kalevala.Character{
        id: "npc:chen",
        name: "陈玄风",
        pid: coagent_pid,
        room_id: "huanghe:shulin",
        meta: %NonPlayerMeta{
          vitals: Vitals.new(),
          stats: Stats.new(),
          combat: Combat.new(),
          coagents: [%{"id" => "taohua_mei", "startroom" => nil, "help_msg" => @black_wind}]
        }
      }

      Kantele.Character.CombatEvent.start(conn(mate), %{
        topic: "combat/start",
        data: %{enemy: enemy(), initiator_id: "other"}
      })

      assert_receive %Event{topic: "coagent/help", data: data}, 3000
      assert data.help_msg == @black_wind
      assert data.mate_name == "陈玄风"

      :ets.delete(Kantele.Communication.Subscribers, "characters:taohua_mei")
    end
  end

  describe "CoagentEvent.help（feature/coagent.c start_help）" do
    test "同房间 + help_msg → 广播黑风双煞台词，且不叠冷笑" do
      result = CoagentEvent.help(conn(coagent()), help_event(@black_wind))

      texts = channel_texts(result)
      assert texts =~ "居然欺负到我们黑风双煞头上来了，死吧！"
      refute texts =~ "冷笑不止"
    end

    test "help_msg（kill_ob 覆写路径）异地 → 不追击、不广播（LPC present() 为 nil）" do
      result = CoagentEvent.help(conn(coagent(room_id: "taohua:haitan")), help_event(@black_wind))

      assert channel_texts(result) == ""
      assert latest(result).room_id == "taohua:haitan"
    end

    test "help_msg（kill_ob 覆写路径）帮手已在战斗 → 不助战（LPC !is_fighting()）" do
      attacker = %{id: "player:2", pid: self(), name: "另一人", room_id: "huanghe:shulin"}
      {combat, _} = Combat.add_enemy(Combat.new(), attacker)

      result = CoagentEvent.help(conn(coagent(combat: combat)), help_event(@black_wind))

      assert channel_texts(result) == ""
    end

    test "同房间 + 无 help_msg → 广播 coagent.c 的冷笑台词（含 rude）" do
      result = CoagentEvent.help(conn(coagent()), help_event(nil))

      texts = channel_texts(result)
      assert texts =~ "冷笑不止"
      assert texts =~ "好个直娘贼！你也来添乱？"
    end

    test "异地 → 广播「微微一愣…扑了出去」并落地应声" do
      result = CoagentEvent.help(conn(coagent(room_id: "taohua:haitan")), help_event(nil))

      texts = channel_texts(result)
      assert texts =~ "微微一愣，似乎听到了什么，双足一点，扑了出去。"
      # LPC random(2) 二选一；$N 已被 broadcast_vision 归一为 {npc}
      assert texts =~ "不必惊慌" or texts =~ "还有我{npc}呢，接招"
      # 落地房间已切换到 mate 所在房间
      assert latest(result).room_id == "huanghe:shulin"
    end

    test "已在杀该目标（{:already}）→ 一句话都不说" do
      attacker = %{id: "player:1", pid: self(), name: "攻击者", room_id: "huanghe:shulin"}
      {combat, _} = Combat.add_enemy(Combat.new(), attacker)

      result = CoagentEvent.help(conn(coagent(combat: combat)), help_event(@black_wind))

      assert channel_texts(result) == ""
    end

    test "已在助战（{:noop}）→ 不参战" do
      combat = Combat.set_helping(Combat.new(), true)

      result =
        CoagentEvent.help(
          conn(coagent(room_id: "taohua:haitan", combat: combat)),
          help_event(nil)
        )

      assert channel_texts(result) == ""
    end
  end

  describe "CoagentEvent.finish（finish_help）" do
    test "助战结束 → 两句走动文案" do
      result = CoagentEvent.finish(conn(coagent(room_id: "huanghe:shulin")))

      texts = channel_texts(result)
      assert texts =~ "看了看四周，匆匆地离开了。"
      assert texts =~ "匆匆地赶了过来，拍了拍尘土，仿佛什么都没有发生似的。"
      assert latest(result).room_id == "taohua:dating"
    end
  end

  # ---- 构造 ----

  defp help_event(help_msg) do
    data = %{
      attacker: %{
        id: "player:1",
        pid: self(),
        name: "攻击者",
        room_id: "huanghe:shulin",
        rude: "直娘贼"
      },
      mate_room: "huanghe:shulin",
      mate_id: "npc:chen",
      mate_name: "陈玄风"
    }

    data = if help_msg, do: Map.put(data, :help_msg, help_msg), else: data
    %{topic: "coagent/help", data: data}
  end

  defp coagent(opts \\ []) do
    room_id = Keyword.get(opts, :room_id, "huanghe:shulin")
    combat = Keyword.get(opts, :combat, Combat.new())

    %Kalevala.Character{
      id: "npc:mei",
      name: "梅超风",
      pid: self(),
      room_id: room_id,
      meta: %NonPlayerMeta{
        vitals: Vitals.new(),
        stats: Stats.new(),
        combat: combat,
        combat_config: %NPCConfig{spawn_room_id: "taohua:dating"},
        coagents: [%{"id" => "taohua_chen", "startroom" => nil, "help_msg" => @black_wind}]
      }
    }
  end

  defp enemy do
    %Kalevala.Character{
      id: "player:1",
      name: "攻击者",
      pid: self(),
      room_id: "huanghe:shulin"
    }
  end

  defp conn(character) do
    %Conn{
      character: character,
      private: %Conn.Private{channel_changes: []},
      output: [],
      session: %{}
    }
  end

  defp latest(conn), do: conn.private.update_character || conn.character

  defp channel_texts(conn) do
    conn.private.channel_changes
    |> Enum.map(fn
      {:publish, _channel, %Kalevala.Event{data: %{text: text}}, _opts, _fun} -> text
      _ -> ""
    end)
    |> Enum.join()
  end
end
