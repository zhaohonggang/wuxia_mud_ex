defmodule Kantele.World.OuyangkeAccept do
  @moduledoc """
  欧阳克收「女人」的完整状态机（LPC `kungfu/class/ouyang/ouyangke.c:174-323`
  `accept_object`，以及 `do_back()` 第 325-341 行）。

  ## LPC 原文（逐段对应）

  ```lpc
  int accept_object(object who, object ob)
  {
      object obn;
      int addition;

      if (! who || environment(who) != environment()) return 0;
      if (! objectp(ob)) return 0;
      if (! present(ob, who)) return notify_fail("你没有这件东西。\\n");

      if (! ob->is_character() || (string)ob->query("gender") != "女性")
      {
          command("say 我欧阳克不需要这件东西。");
          return 0;
      }

      if (ob->is_corpse())
      {
          command("slap " + who->query("id"));
          command("say 好嘛你，居然拿具尸体来糊弄我，找晦气啊？");
          return 0;
      }

      if ((string)ob->query("born_family") == "欧阳世家")
      {
          command("kick " + who->query("id"));
          command("slap " + who->query("id"));
          command("say 我靠！你胆子可真不小，连我的胞妹你也敢欺负？");
          return 1;
      }

      if (environment(this_object())->query("short") == "丽春院")
      {
          command("say 我已经有女人了，你改天再送来吧。");
          return 0;
      }

      if ((int)ob->query("age") <18) { command("fear"); command("say 未成年少女我怎敢要！"); return 0; }
      if ((int)ob->query("age") > 29) { command("say 这种老古董还是留给你自己吧！"); return 0; }

      addition = 0;
      if (userp(ob))
      {
          if (sizeof(ob->query("sex")) > 4 + 2 ) { command("say 靠！这种女人人尽可夫，我欧阳克可不想要。"); return 0; }
          if (ob->query("per") < 25) { command("shrug"); command("say 这……这种货色也未免差了点，你也找个漂亮些的啊。"); return 0; }
          addition += ob->query("per");
          if ((int) ob->query("sex/times") == 0) { command("say 哇，这还是个处女，怎么也得多给你点辛苦费！"); addition += 30; }
      }

      if (ob->query("sex/欧阳克") >= 3) { command("shake"); command("say 这女人我已经玩腻了，你自个留着吧。"); return 0; }

      obn=new("/clone/money/silver");
      obn->set_amount(20 + addition);
      obn->move(who);
      who->add("shen", -addition);
      who->add("can_learn/lingshe-quan/count", 1 + random(5));
      if (who->query("can_learn/lingshe-quan/count") > 10)
      {
          tell_object(who, HIC "\\n既然你帮了我这么多次,就传授你几手武功吧。\\n" NOR);
          who->set("can_learn/lingshe-quan/ke", 1);
      }

      message_vision(HIC "$n" HIC "把" + ob->name() + HIC "交给了$N" HIC "。\\n\\n" NOR, this_object(), who);
      message_vision(HIY "$N" HIY "一把把" + ob->name() + HIY "揽在怀里，对$n" HIY "说：这点银子是你的辛苦费，咱回头见。\\n说完，就携着" + ob->name() + HIY "往丽春院奔去。\\n" NOR, this_object(), who);

      ob->move("/d/city/lichunyuan");
      move("/d/city/lichunyuan");

      message_vision("$N抱着昏迷不醒的$n走了进来。\\n", this_object(), ob);

      ob->add("sex/欧阳克", 1);
      ob->add("sex/times",  1);
      if (ob->query("sex/times") == 1) ob->set("sex/first", "欧阳克");

      ob->revive();
      tell_object(ob, HIY "你刚刚挣开眼睛，却发现一个人正抱着你，你大叫一声，几乎晕了过去。\\n\\n" NOR);
      command("kiss " + ob->query("id"));
      command("say 嘻嘻，你慌什么么嘛，可是" + who->name() + "把你送过来的啊。");
      shout(sprintf(HIW "\\n%s(%s)大声喊道：救命啊……救…救命………\\n\\n" NOR, ob->name() + HIW, ob->query("id")));

      if (! userp(ob))
      {
          ob->set("chat_chance", 15);
          ob->set("chat_msg", ({...}));
      }

      remove_call_out("do_back");
      call_out("do_back", 10 + random(10));
      return -1;
  }
  ```

  ## ex 侧的进程边界

  本模块跑在**欧阳克自己的进程**里（`characters/accept_character` 事件）。
  所有门控只依赖「被背着的人」的快照（`Kantele.Character.Carry.entry_from/1`
  已经把 `gender/age/per/userp/born_family/sex` 一次性取齐），因此可以就地判定。

  唯一跨进程的是**赠予者的奖励结算**：`shen` / 银两 / `can_learn` 计数都在玩家
  `meta` 上，NPC 进程写不到。故按 `JiumozhiBookAccept` 的既有模式，
  把结算参数随 `give_character_object/result` 事件发回赠予者进程，
  由 `Kantele.Character.GiveEvent.result_character_object/2` 落地。

  ## 与 LPC 的三处偏差（如实登记）

  1. **银两以 `meta.coins` 结算**：LPC 是 `new("/clone/money/silver")` 生成
     银两对象塞进背包；ex 的货币单一存量是扁平 `meta.coins`，
     故 `20 + addition` 两白银折算 `(20 + addition) * 100` 铜钱。
  2. **胞妹分支（`return 1`）不把胞妹塞进欧阳克背包**：LPC 返回 1 后
     `give.c` 会继续 `obj->move(who)`，让她挂在欧阳克身上。ex 的 NPC 元数据
     没有 `carrying` 字段，且玩家可见行为完全相同（都被踢被骂、人不在你手里），
     故改为「落回地面」并保留 LPC 三句台词。
  3. **抽泣 `chat_msg`** 改由 `Kantele.Character.CarryEvent` 定时投递
     （见该模块文档：ex 的闲聊节点在装载期编进行为树，无运行时改写入口）。
  """

  alias Kalevala.Event
  alias Kantele.Character.Carry
  alias Kantele.Character.Combat
  alias Kantele.Character.Teleport
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers

  import Kalevala.Character.Conn, only: [put_character: 2]

  @lichunyuan "city:lichunyuan"
  @lichunyuan_short "丽春院"

  @doc """
  入口：由 `Kantele.Character.GiveEvent.accept_character/2` 在欧阳克进程里调用。

  `carried` 是 `Kantele.Character.Carry.entry_from/1` 生成的快照。
  """
  def handle(conn, npc, carried, data, _from_name, _rule \\ nil) do
    addition_base = addition_of(carried)

    case gate(npc, carried) do
      {:reject, lines} ->
        reject(conn, npc, data, lines)

      {:keep, lines} ->
        # LPC `return 1`：收下但什么都不做（胞妹分支）
        conn = broadcast_lines(conn, npc, lines)
        settle(conn, npc, carried, data, 0, :keep)

      {:accept, lines, addition} ->
        conn = broadcast_lines(conn, npc, lines)
        settle(conn, npc, carried, data, addition || addition_base, :accept)
    end
  end

  # ---- 八道门（顺序与 LPC 完全一致）----

  defp gate(npc, carried) do
    gender = Map.get(carried, :gender)
    age = Map.get(carried, :age) || 0
    per = Map.get(carried, :per) || 0
    userp = Map.get(carried, :userp) == true

    cond do
      gender != "女性" ->
        {:reject, say("我欧阳克不需要这件东西。")}

      corpse?(carried) ->
        {:reject, say("好嘛你，居然拿具尸体来糊弄我，找晦气啊？")}

      Map.get(carried, :born_family) == "欧阳世家" ->
        {:keep,
         [
           "{npc}飞起一脚，把{name}踹了个跟头。",
           "{npc}反手一个耳光，打得{name}眼冒金星。",
           say("我靠！你胆子可真不小，连我的胞妹你也敢欺负？")
         ]}

      in_lichunyuan?(npc) ->
        {:reject, say("我已经有女人了，你改天再送来吧。")}

      age < 18 ->
        {:reject, ["{npc}露出害怕的神色。", say("未成年少女我怎敢要！")]}

      age > 29 ->
        {:reject, say("这种老古董还是留给你自己吧！")}

      # 以下仅对玩家目标生效（LPC `if (userp(ob))`）
      userp and map_size(Map.get(carried, :sex) || %{}) > 6 ->
        {:reject, say("靠！这种女人人尽可夫，我欧阳克可不想要。")}

      userp and per < 25 ->
        {:reject, ["{npc}耸了耸肩。", say("这……这种货色也未免差了点，你也找个漂亮些的啊。")]}

      # LPC `ob->query("sex/欧阳克") >= 3`（在 userp 块之外，NPC 也判）
      Carry.sex_count(carried, "欧阳克") >= 3 ->
        {:reject, ["{npc}摇了摇头。", say("这女人我已经玩腻了，你自个留着吧。")]}

      true ->
        {:accept, maybe_virgin_line(carried, userp), addition_of(carried)}
    end
  end

  # LPC `if (sex/times == 0) { command("say 哇，这还是个处女…"); addition += 30; }`
  defp maybe_virgin_line(carried, true) do
    if Carry.sex_count(carried, "times") == 0 do
      [say("哇，这还是个处女，怎么也得多给你点辛苦费！")]
    else
      []
    end
  end

  defp maybe_virgin_line(_carried, _userp), do: []

  # LPC：`addition = 0; if (userp) { addition += per; if (times == 0) addition += 30; }`
  defp addition_of(carried) do
    if Map.get(carried, :userp) == true do
      per = Map.get(carried, :per) || 0
      per + if(Carry.sex_count(carried, "times") == 0, do: 30, else: 0)
    else
      0
    end
  end

  defp corpse?(carried) do
    case Map.get(carried, :status) do
      status when is_binary(status) -> String.contains?(status, "尸体")
      _ -> false
    end
  end

  # LPC `environment(this_object())->query("short") == "丽春院"`
  defp in_lichunyuan?(npc) do
    case Map.get(npc, :room_id) do
      room_id when is_binary(room_id) ->
        Room.snapshot(room_id).attrs["short"] == @lichunyuan_short

      _ ->
        false
    end
  end

  # ---- 拒收 ----

  defp reject(conn, npc, data, lines) do
    lines = List.wrap(lines)
    conn = broadcast_lines(conn, npc, lines)

    reply(data, %{
      ok: false,
      reason: lines |> List.last() |> strip_placeholders()
    })

    conn
  end

  # ---- 成交 ----

  defp settle(conn, npc, carried, data, addition, mode) do
    from_name = Map.get(data, :from_name) || "那个人"
    carried_name = Map.get(carried, :name) || "她"

    # LPC 第 271-278 行：两条 message_vision（此时双方都还在原房间）
    conn =
      if mode == :accept do
        broadcast_lines(conn, npc, [
          say("#{carried_name}交给了#{from_name}。"),
          say(
            "一把把#{carried_name}揽在怀里，对#{from_name}说：这点银子是你的辛苦费，咱回头见。" <>
              "说完，就携着#{carried_name}往丽春院奔去。"
          )
        ])
      else
        conn
      end

    # 结算参数回传赠予者进程（shen / 银两 / can_learn 都在玩家 meta 上）
    #
    # `can_learn_add`：LPC `who->add("can_learn/lingshe-quan/count", 1 + random(5))`
    # 其中 LPC `random(5)` 取值 **0..4** ⇒ 结果为 **1..5**。
    # Elixir `:rand.uniform(5)` 取值 1..5，故这里直接用它（不要再 +1）。
    reply(data, %{
      ok: true,
      carried_id: Map.get(carried, :id),
      carried_name: carried_name,
      coins: (20 + addition) * 100,
      shen_delta: -addition,
      can_learn_add: :rand.uniform(5),
      accepted?: mode == :accept
    })

    if mode == :accept do
      conn
      |> put_character(npc)
      |> Teleport.teleport(@lichunyuan)
      |> then(fn conn ->
        # 被背着的女子：sex 计数 + 复活 + 传送到丽春院 + 抽泣
        notify_carried(carried, from_name)
        conn
      end)
      |> then(fn conn ->
        conn =
          Helpers.broadcast_vision(
            conn,
            @lichunyuan,
            "{npc}抱着昏迷不醒的#{carried_name}走了进来。\n"
          )

        schedule_do_back(conn)
      end)
    else
      # 胞妹分支：她落回地面（见模块文档「偏差 2」）
      Carry.unmark(Map.get(carried, :id))
      conn
    end
  end

  defp notify_carried(carried, from_name) do
    case Map.get(carried, :pid) do
      pid when is_pid(pid) ->
        send(pid, %Event{
          from_pid: self(),
          topic: "characters/taken_by_ouyangke",
          data: %{by_name: from_name}
        })

        :ok

      _ ->
        :ok
    end
  end

  defp reply(data, payload) do
    case Map.get(data, :reply_to) do
      pid when is_pid(pid) ->
        send(pid, %Event{
          from_pid: self(),
          topic: "give_character_object/result",
          data: payload
        })

        :ok

      _ ->
        :ok
    end
  end

  # ---- do_back（LPC 第 325-341 行）----

  @doc """
  `do_back()` 定时回调（`npc/ouyangke_do_back` 事件，由 `Kantele.NPC.OuyangKe` 转发）。

  LPC：

      void do_back()
      {
          remove_call_out("do_back");
          if (base_name(environment()) == query("startroom")) return;
          if (! living(this_object()) || is_busy() || is_fighting())
          { call_out("do_back", 10 + random(10)); return; }
          message_vision(HIW "$N" HIW "轻摇羽扇，飘然而去。\\n" NOR, this_object());
          move(query("startroom"));
          message_vision(HIW "$N" HIW "轻摇羽扇，施施然的走了过来。\\n" NOR, this_object());
      }
  """
  def do_back(conn) do
    npc = current(conn)
    startroom = startroom_of(npc)

    cond do
      is_nil(startroom) or Map.get(npc, :room_id) == startroom ->
        conn

      not Carry.living?(npc) or busy_or_fighting?(npc) ->
        schedule_do_back(conn, npc)

      true ->
        conn
        |> Helpers.broadcast_vision(npc.room_id, "{npc}轻摇羽扇，飘然而去。\n")
        |> Teleport.teleport(startroom)
        |> then(&Helpers.broadcast_vision(&1, startroom, "{npc}轻摇羽扇，施施然的走了过来。\n"))
    end
  end

  @doc """
  投递 `do_back` 定时（LPC `call_out("do_back", 10 + random(10))`）。

  `opts[:delay_ms]` 供测试注入固定延迟；生产路径不传，按 LPC 掷 10~19 秒。
  """
  def schedule_do_back(conn, npc \\ nil, opts \\ []) do
    npc = npc || current(conn)
    delay = Keyword.get_lazy(opts, :delay_ms, &do_back_delay_ms/0)

    case Map.get(npc, :pid) || self() do
      pid when is_pid(pid) ->
        Process.send_after(
          pid,
          %Event{from_pid: self(), topic: "npc/ouyangke_do_back", data: %{}},
          delay
        )

      _ ->
        :ok
    end

    conn
  end

  # 运行态角色（`put_character` 之后 `conn.character` 是旧快照）
  defp current(conn), do: conn.private.update_character || conn.character

  @doc """
  `do_back` 定时毫秒数（LPC `10 + random(10)`）。

  LPC `random(10)` 取值 **0..9** ⇒ 10~19 秒；Elixir `:rand.uniform(10)` 是 1..10，
  故写成 `9 + uniform(10)`。导出仅供测试核对区间，生产调用走 `schedule_do_back/3`。
  """
  @doc false
  def do_back_delay_ms, do: (9 + :rand.uniform(10)) * 1000

  defp startroom_of(npc) do
    case Map.get(npc.meta, :combat_config) do
      %{spawn_room_id: room_id} when is_binary(room_id) -> room_id
      _ -> nil
    end
  end

  # LPC `! living(this_object()) || is_busy() || is_fighting()`
  defp busy_or_fighting?(npc) do
    case Map.get(npc.meta, :combat) do
      %Kantele.Character.Combat{} = combat ->
        Combat.busy?(combat) or Combat.fighting?(combat)

      _ ->
        false
    end
  end

  # ---- 文案 ----

  # LPC `command("say ...")` → `{npc}说道：...`
  defp say(text), do: "{npc}说道：#{text}"

  defp broadcast_lines(conn, npc, lines) do
    Enum.reduce(List.wrap(lines), conn, fn line, acc ->
      Helpers.broadcast_vision(acc, npc.room_id, String.replace(line, "$N", "{npc}") <> "\n")
    end)
  end

  # 回执里给玩家的拒收理由：去掉 `{npc}说道：` 前缀
  defp strip_placeholders(text) do
    text
    |> String.replace("{npc}说道：", "")
    |> String.replace("{name}", "你")
  end
end
