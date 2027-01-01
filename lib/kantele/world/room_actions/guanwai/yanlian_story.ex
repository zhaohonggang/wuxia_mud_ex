defmodule Kantele.World.RoomActions.Guanwai.YanlianStory do
  @moduledoc """
  关外华盖峰 / 梯云峰「刀剑归真」隐藏剧情（LPC `d/guanwai/huagai.c` 与
  `d/guanwai/tiyun.c` 的 `do_yanlian` + `learn_blade`/`learn_sword`）。

  两处形状完全相同，仅门槛技能、缺失技能、人物性格、对白中两处台词与
  最终传授技能不同；本模块收敛共用时序，两间房各留薄 handler。

  LPC `do_yanlian`:

      if (!arg || arg != "daojian-guizhen") return 0;
      if (<主技能> >= 250
          && <character 命中>
          && !<缺失技能>
          && <手持刀/剑>
          && random(10) == 1 && query("shen") > 50000) {
          if (query_temp("learn_now")) return notify_fail("等你忙完了再说。\\n");
          set_temp("learn_now", 1);
          write("你开始演练刀剑归真。\\n");
          write("但是你却发现你连一点<缺失技能>都不会，……\\n");
          start_busy(3);
          remove_call_out("learn_<x>"); call_out("learn_<x>", 3, me);
      } else return 0;

  LPC `learn_blade`/`learn_sword`：每 3 秒 `start_busy(3)` + `write(msg[i])`，
  到末段 `set_skill("<传授技能>", 1)`、清 `learn_now`。
  LPC 的 `i` 是房间全局变量（多人同处会串台）；EX 改为按玩家 temp 保存
  当前步号 `yanlian_step:<room_id>`，避免跨玩家污染，其余文案与时序逐字保留。
  """

  use Kantele.World.RoomAction

  alias Kalevala.Event
  alias Kantele.World.RoomActions.Huashan.Common
  alias Kantele.World.RoomActions.Trigger
  alias Kantele.World.RoomActions.Wudu.Common, as: WuduCommon

  @arg "daojian-guizhen"
  @flag_learning "learn_now"
  @interval_ms 3_000

  @msg_busy "等你忙完了再说。\n"

  @msg_start "你开始演练刀剑归真。\n"

  @configs %{
    "guanwai:huagai" => %{
      main_skill: "miaojia-jian",
      missing_skill: "hujia-daofa",
      grant_skill: "hujia-daofa",
      characters: ["光明磊落"],
      missing_hint: "但是你却发现你连一点胡家刀法都不会，难以继续演练，你长叹一声，心中暗怪命运总捉弄…\n",
      messages: [
        "\n突然，一阵洪亮声音从山峰间传来……\n\n",
        "神秘高人：“可惜，可惜啊！”\n\n",
        "你不禁心中一惊，暗想：“此人内力惊人，难道是隐居在这山谷中的高人？”\n",
        "你运起内力大声说道：“敢问前辈为何方高人，为何叹息？”\n\n",
        "神秘高人道：“阁下可是中原苗家弟子？”\n\n",
        "你回答道：“正是，前辈有何指教？莫非前辈认识尊师？\n\n",
        "神秘高人顿了顿继续道：“往事休要再提……你刚才可是在演练刀剑归真？”\n\n",
        "你叹了一口气道：“哎！只怕在下今生是无缘窥视刀剑归真之上乘境界了！”\n",
        "你继续道：“在下穷尽毕生精力也未有缘学得半点胡家刀法的招式，既然这样，在下也只有认命了……”\n\n",
        "神秘高人大笑道：“阁下何处此言，习武之人立于江湖，武功高低为次，「惩恶扬善、锄强扶弱」为主，阁下岂能\n为此而灰心失意？\n\n",
        "你爽朗地笑道：“前辈果真高人，在下听得前辈教诲茅舍顿开，他日行走江湖定会以「惩恶扬善、锄强扶弱」为重！”\n\n",
        "神秘高人大笑道：“难得阁下有此宽大胸襟，你我也算是有缘人，我就传你一个武功口诀，他日定会有用得到的地方！”\n\n",
        "说罢，神秘高人将口诀一五一十的传授于你，你一一记于心中 ……\n\n",
        "你忽然想起什么事情，急忙问道：“前辈，这武功可是 ………”\n\n",
        "你发现你的声音回荡于山谷间，那神秘高人早已隐去！\n\n",
        "你学会了「胡家刀法」！\n\n"
      ]
    },
    "guanwai:tiyun" => %{
      main_skill: "hujia-daofa",
      missing_skill: "miaojia-jian",
      grant_skill: "miaojia-jian",
      characters: ["光明磊落", "国士无双"],
      missing_hint: "但是你却发现你连一点苗家剑法都不会，难以继续演练，你长叹一声，心中暗怪命运总捉弄…\n",
      messages: [
        "\n突然，一阵洪亮声音从山峰间传来……\n\n",
        "神秘高人：“可惜，可惜啊！”\n\n",
        "你不禁心中一惊，暗想：“此人内力惊人，难道是隐居在这山谷中的高人？”\n",
        "你运起内力大声说道：“敢问前辈为何方高人，为何叹息？”\n\n",
        "神秘高人道：“阁下可是胡家刀法的传人？”\n\n",
        "你回答道：“正是，前辈有何指教？莫非前辈认识尊师？\n\n",
        "神秘高人顿了顿继续道：“往事休要再提……你刚才可是在演练刀剑归真？”\n\n",
        "你叹了一口气道：“哎！只怕在下今生是无缘窥视刀剑归真之上乘境界了！”\n",
        "你继续道：“在下穷尽毕生精力也未有缘学得半点苗家剑法的招式，既然这样，在下也只有认命了……”\n\n",
        "神秘高人大笑道：“阁下何处此言，习武之人立于江湖，武功高低为次，「惩恶扬善、锄强扶弱」为主，阁下岂能\n为此而灰心失意？\n\n",
        "你爽朗地笑道：“前辈果真高人，在下听得前辈教诲茅舍顿开，他日行走江湖定会以「惩恶扬善、锄强扶弱」为重！”\n\n",
        "神秘高人大笑道：“难得阁下有此宽大胸襟，你我也算是有缘人，我就传你一个武功口诀，他日定会有用得到的地方！”\n\n",
        "说罢，神秘高人将口诀一五一十的传授于你，你一一记于心中 ……\n\n",
        "你忽然想起什么事情，急忙问道：“前辈，这武功可是 ………”\n\n",
        "你发现你的声音回荡于山谷间，那神秘高人早已隐去！\n\n",
        "你学会了「苗家剑法」！\n\n"
      ]
    }
  }

  def config(room_id), do: @configs[room_id]

  def step_key(room_id), do: "yanlian_step:#{room_id}"

  @impl true
  def run(conn, %{verb: "yanlian", trailing: arg, room_id: room_id}) do
    case {config(room_id), String.trim(arg)} do
      {nil, _} ->
        :not_handled

      {_config, @arg} ->
        start_if_eligible(conn, room_id)

      _ ->
        :not_handled
    end
  end

  def run(_conn, _params), do: :not_handled

  defp start_if_eligible(conn, room_id) do
    config = config(room_id)
    character = Common.current(conn)

    cond do
      not eligible?(character, config) ->
        :not_handled

      not roll_pass?(conn) ->
        :not_handled

      Common.truthy?(Trigger.temp(conn, @flag_learning)) ->
        Common.render(conn, @msg_busy)

      true ->
        conn
        |> Common.put_temp(@flag_learning, 1)
        |> Common.put_temp(step_key(room_id), 0)
        |> Common.start_busy(3)
        |> Common.render(@msg_start)
        |> Common.render(config.missing_hint)
        |> schedule_step(room_id, Common.current(conn).pid)
    end
  end

  # LPC 六重门槛按原顺序判定
  defp eligible?(character, config) do
    stats = Common.stats(character)

    Common.skill(character, config.main_skill) >= 250 and
      WuduCommon.character_alignment(character) in config.characters and
      not Common.truthy?(Common.skill(character, config.missing_skill)) and
      Trigger.weapon_skill_type(character) in ["blade", "sword"] and
      (Map.get(stats, :shen) || 0) > 50_000
  end

  # LPC random(10) == 1；`conn.private[:yanlian_roll_pass]` 可显式覆盖便于定向测试
  defp roll_pass?(conn) do
    case Map.get(conn.private, :yanlian_roll_pass) do
      override when is_boolean(override) -> override
      _ -> :rand.uniform(10) == 1
    end
  end

  defp schedule_step(conn, room_id, pid) when is_pid(pid) do
    :timer.apply_after(@interval_ms, __MODULE__, :fire, [pid, room_id])
    conn
  end

  defp schedule_step(conn, _room_id, _pid), do: conn

  def fire(pid, room_id) when is_pid(pid) do
    send(pid, %Event{
      from_pid: self(),
      topic: "trap/effect",
      data: %{effects: [{:yanlian_step, room_id}]}
    })

    :ok
  end

  def fire(_pid, _room_id), do: :ok

  # TrapEvent 收到 {:yanlian_step, room_id} 后调用：输出当前段、推进下一步/结业。
  def step(conn, room_id) do
    config = config(room_id)

    if is_nil(config) or
         not Common.truthy?(Trigger.temp(conn, @flag_learning)) or
         Common.current(conn).room_id != room_id do
      conn
    else
      idx = Trigger.temp(conn, step_key(room_id), 0) |> to_int()
      messages = config.messages
      text = Enum.at(messages, idx)

      conn =
        conn
        |> Common.start_busy(3)
        |> Common.render(text)

      if idx >= length(messages) - 1 do
        conn
        |> grant_skill(config.grant_skill)
        |> Common.delete_temp(@flag_learning)
        |> Common.delete_temp(step_key(room_id))
      else
        conn
        |> Common.put_temp(step_key(room_id), idx + 1)
        |> schedule_step(room_id, Common.current(conn).pid)
      end
    end
  end

  defp grant_skill(conn, skill_name) do
    stats = Common.stats(conn |> Common.current())
    skills = Map.put(stats.skills || %{}, skill_name, 1)
    Common.put_stats(conn, %{stats | skills: skills})
  end

  defp to_int(v) when is_integer(v), do: v
  defp to_int(v) when is_binary(v), do: String.to_integer(v)
  defp to_int(_), do: 0
end
