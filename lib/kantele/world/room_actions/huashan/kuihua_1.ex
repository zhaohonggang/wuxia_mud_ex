defmodule Kantele.World.RoomActions.Huashan.Kuihua1 do
  @moduledoc """
  华山后山「偷听岳不群夫妇对话」剧情（`d/huashan/kuihua_1.c`，`#64`）。

  - `init()`：仅当 `clone_lib:kuihua1` 尚未发放、房间 state `begin`/`over` 未置、
    且玩家 `gender == "无性"` 时，置 `jiasha = 1` 并提示「忽然听见上方窗户传来阵阵耳语」；
  - `view|wang window|chuanghu|chuang`：同性别/剧情门控后，置 `begin = 1`、
    `start_busy(43)`，并按 LPC `call_out("do_talk1..20", 4/6)` 延时逐段播报；
  - 第 20 段：若袈裟仍未被取走，置 `over = 1`、发放 `clone_lib:kuihua1`、
    首次额外奖励经验/潜能/阅历并置 `skybook/xiaoao/baodian`；否则袈裟坠崖。

  `call_out` 延时链由 `:timer.apply_after/4` 逐段排定；广播走 `Room.tell_room/3`
  （直接嵌入 `$N` 玩家名），私聊与结算走 `trap/effect` 事件。
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.Room
  alias Kantele.World.RoomActions.Helpers
  alias Kantele.World.RoomActions.Huashan.Common
  alias Kantele.World.SingletonItems

  @room_id "huashan:kuihua_1"
  @jiasha_item "clone_lib:kuihua1"
  @mark "skybook/xiaoao/baodian"

  @init_hint "你刚到这里，忽然听见上方窗户传来阵阵耳语，不禁想朝窗户望(view)去！\n"
  @what_look "你要看什么？\n"
  @closed "一扇紧闭着的窗户，没什么好瞧的。\n"
  @busy_talk "窗户里两个人影正在谈话，要偷听就别动。\n"
  @begin_vision "$N望窗户瞧去，只见窗前立着两个淡淡的人影，正在低声细语，$N忍耐不住好奇，悄悄的走到窗前偷听两人的对话。\n"

  @lines %{
    1 => "\n只听得一位女子的声音说道：“师哥，我觉得你近来神色不对，是不是练那紫霞神功有\n些儿麻烦？可别太求精进，惹出乱子来。”听声音似乎是华山掌门夫人宁中则。\n",
    2 => "\n又听得一位尖声尖气的声音说道：“没有啊，我练功顺利得很。”那声音依稀便是华山的掌门岳不群，你不竟大吃一惊。\n",
    3 => "\n那女子又道：“你别瞒我，为甚么你近来说话的嗓子变了，又尖又高，倒像女人似的。”\n",
    4 => "\n那男子怒道：“胡说八道！我说话向来就是这样的。”\n",
    5 => "\n你听得那男子说这句话，嗓声果然相当尖，确像是个女子在大发脾气。\n",
    6 => "\n那女子接着说道：“还说没变？你一生之中，就从来没对我这样说过话。我俩夫妇多年，\n你心中有甚么解不开的事，何以瞒我？”\n",
    7 => "\n那男子又道：“有甚么解不开的事？嗯，嵩山之会不远，左冷禅意图吞并四派，其心昭\n然若揭。我为此烦心，那也是有的。”\n",
    8 => "\n那女子哼了一声，道：“我看还不止于此。”\n",
    9 => "\n那男子尖声道：“你便是瞎疑心，此外更有甚么？”\n",
    10 =>
      "\n那女子声音十分平静，说道：“我说了出来，你可别发火。我知道你是冤枉了冲儿。那\n日冲儿受伤昏迷，我替他止血治伤之时，见到他身上有件袈裟，写满了字，似乎是剑法\n之类。第二次替他换药，那件袈裟已经不见了，其时冲儿仍然昏迷未醒。这段时候之中，\n除了你我二人，并无别人进房。这件袈裟可不是我拿的。”\n",
    11 => "\n那男子几次插口说话，但均只含糊不清的说了一两个字，便没再说下去……\n",
    12 =>
      "\n那女子语声渐转柔和，说道：“师哥，我华山一派的剑术，自有独到的造诣，紫霞神功\n的气功更是不凡，以此与人争雄，自亦足以树名声于江湖，原不必再去另学别派剑术。\n只是近来左冷禅野心大炽，图并四派。华山一派在你手里，说甚么也不能沦亡于他的手\n中。咱们再联络了泰山、恒山、衡山三派，到时以四派斗他一派，我看还是占了六成赢\n面，就算真的不胜，大伙儿轰轰烈烈的剧斗一场，将性命送在嵩山，也就是了，到了九\n泉之下也不致愧对华山派的列祖列宗。”\n",
    13 => "\n那男子大声道：“你怎知我在学辟邪剑法？你……你……在偷看我吗？”\n",
    14 => "\n那女子说道：“我又何必偷看这才知道？你说话的声音，就已经全然变了，人人都听得\n出来，难道你自己反而不觉得？每天早晨，你被窝里总是落下了许多胡须……”\n",
    15 => "\n那男子尖叫一声，问道：“你瞧见了？语音甚是惊怖。”\n",
    16 => "\n那女子叹道：“我早瞧见了，一直不说。你粘的假须，能瞒过旁人，却怎瞒得过和你做\n了几十年夫妻的枕边之人？”\n",
    17 => "\n那男子见事已败露，无可再辩，隔了良久，问道：“旁人还有谁知道了？”\n",
    18 => "\n那女子说道：“没有，珊儿和平之也不知道”\n",
    19 => "\n那男子沉吟片刻，说道：“好，我听你的劝，这件袈裟，我立即毁去，再慢慢想法替令\n狐冲洗刷清白。这路剑法，今后也不练了。”\n",
    20 =>
      "\n$N大吃一惊，便想出声阻止，剑谱乃不世之物，管他有益有害，岳老贼可无权毁去。便\n在此时，只听得窗子呀的一声打开，$N急忙缩头，眼前红光一闪，那件袈裟飘将了下来，\n跟着窗子又即关上。眼看那袈裟从身旁飘过，$N伸手一抓，差了数尺，没能抓到。"
  }

  @caught_tail "顿时$N将生死置之度外，右手搭在崖上，左脚拚命向外一勾，只觉脚尖似乎碰到了袈裟，立\n即缩将回来，当真幸运得紧，竟将那袈裟勾到了，没落入天声峡下的万仞深渊中。\n\n"
  @missed_tail "袈裟顿时落入天声峡下的万仞深渊中。\n\n"

  # LPC call_out 间隔：1..9 = 4s，10 = 6s，11..19 中 12 = 6s，20 = 4s
  @delays %{
    1 => 4_000,
    2 => 4_000,
    3 => 4_000,
    4 => 4_000,
    5 => 4_000,
    6 => 4_000,
    7 => 4_000,
    8 => 4_000,
    9 => 4_000,
    10 => 6_000,
    11 => 4_000,
    12 => 6_000,
    13 => 4_000,
    14 => 4_000,
    15 => 4_000,
    16 => 4_000,
    17 => 4_000,
    18 => 4_000,
    19 => 4_000,
    20 => 4_000
  }

  @impl true
  def run(conn, %{verb: "do_look", trailing: arg, room_id: @room_id}) do
    arg = String.trim(to_string(arg || ""))

    cond do
      arg not in ["window", "chuanghu", "chuang"] ->
        Helpers.render_to_player(conn, @what_look)

      truthy?(Common.get_room_state(@room_id, "over")) or
          not truthy?(Common.get_room_state(@room_id, "jiasha")) ->
        Helpers.render_to_player(conn, @closed)

      truthy?(Common.get_room_state(@room_id, "begin")) ->
        Helpers.render_to_player(conn, @busy_talk)

      gender_of(Common.current(conn)) != "无性" ->
        Helpers.render_to_player(conn, @closed)

      true ->
        start_story(conn)
    end
  end

  def run(_conn, _params), do: :not_handled

  @doc "`init()` 分支：无性玩家进入且袈裟尚在、剧情未启时提示望窗。"
  def on_enter(conn, @room_id) do
    character = Common.current(conn)

    cond do
      SingletonItems.taken?(@jiasha_item) ->
        conn

      truthy?(Common.get_room_state(@room_id, "begin")) or
          truthy?(Common.get_room_state(@room_id, "over")) ->
        conn

      gender_of(character) != "无性" ->
        conn

      true ->
        Common.put_room_state(@room_id, "jiasha", 1)
        Helpers.render_to_player(conn, @init_hint)
    end
  end

  def on_enter(conn, _room_id), do: conn

  defp start_story(conn) do
    character = Common.current(conn)
    pid = Map.get(character, :pid)
    name = Map.get(character, :name) || "某人"

    Common.put_room_state(@room_id, "begin", 1)
    conn = Common.vision(conn, @room_id, @begin_vision)
    conn = Common.start_busy(conn, 43)

    if is_pid(pid) do
      schedule_steps(1..20, 0, pid, name)
    end

    conn
  end

  defp schedule_steps(steps, acc_ms, pid, name) do
    Enum.each(steps, fn step ->
      delay = acc_ms + Map.fetch!(@delays, step)
      :timer.apply_after(delay, __MODULE__, :fire_step, [step, @room_id, pid, name])
    end)
  end

  @doc "`:timer.apply_after/4` 回调：广播第 step 段对话；第 20 段结算袈裟。"
  def fire_step(step, room_id, pid, name) when is_integer(step) and is_pid(pid) do
    text = Map.get(@lines, step, "")
    Room.tell_room(%Room{id: room_id}, String.replace(text, "$N", name))

    if step == 20 do
      finish_story(room_id, pid)
    end

    :ok
  end

  def fire_step(_step, _room_id, _pid, _name), do: :ok

  defp finish_story(room_id, pid) do
    Common.put_room_state(room_id, "over", 1)
    Common.delete_room_state(room_id, "jiasha")

    effects =
      if SingletonItems.claim(@jiasha_item) == :ok do
        [
          {:text, @caught_tail},
          {:grant_once, @mark,
           [
             {:add, :combat_exp, 11_500},
             {:add, :potential, 1_150},
             {:add, :score, 35},
             {:text, "你成功的取得了葵花宝典！\n通过这次的历练，你获得了11500点经验、1150点潜能以及35点江湖阅历。\n\n"}
           ]},
          {:text_if_in, room_id, "你得到了一件袈裟。\n\n"},
          {:give_item, @jiasha_item}
        ]
      else
        [{:text, @missed_tail}]
      end

    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: effects}
    })
  end

  defp gender_of(character) do
    meta = character.meta || %{}
    env = Map.get(meta, :env) || %{}

    Map.get(env, "gender") || Map.get(env, :gender) || Map.get(meta, :gender) ||
      Map.get(meta, "gender") || ""
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(""), do: false
  defp truthy?(_), do: true
end
