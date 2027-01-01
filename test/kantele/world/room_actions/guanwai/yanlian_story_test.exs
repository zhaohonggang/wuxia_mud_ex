defmodule Kantele.World.RoomActions.Guanwai.YanlianStoryTest do
  @moduledoc """
  P2-B F16/F17 `d/guanwai/huagai.c` 与 `d/guanwai/tiyun.c::do_yanlian` 定向测试。
  """

  use ExUnit.Case, async: false

  import Kalevala.Character.Conn, only: [put_character: 2]

  alias Kalevala.Character.Conn
  alias Kalevala.Character.Conn.Private
  alias Kalevala.Event
  alias Kantele.Character.Combat
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Stats
  alias Kantele.World.RoomActionHandlers
  alias Kantele.World.RoomActions.Guanwai.Huagai.Yanlian, as: HuagaiYanlian
  alias Kantele.World.RoomActions.Guanwai.Tiyun.Yanlian, as: TiyunYanlian
  alias Kantele.World.RoomActions.Guanwai.YanlianStory
  alias Kantele.World.RoomActions.Helpers

  @msg_start "你开始演练刀剑归真。\n"
  @msg_huagai_miss "但是你却发现你连一点胡家刀法都不会，难以继续演练，你长叹一声，心中暗怪命运总捉弄…\n"
  @msg_tiyun_miss "但是你却发现你连一点苗家剑法都不会，难以继续演练，你长叹一声，心中暗怪命运总捉弄…\n"
  @msg_busy "等你忙完了再说。\n"

  describe "注册与分派" do
    test "两房的 do_yanlian 分别注册到 Huagai / Tiyun" do
      assert RoomActionHandlers.lookup("guanwai:huagai", "do_yanlian") ==
               {:ok, {HuagaiYanlian, :run}}

      assert RoomActionHandlers.lookup("guanwai:tiyun", "do_yanlian") ==
               {:ok, {TiyunYanlian, :run}}
    end

    test "非 daojian-guizhen 参数 / 其它房间 → :not_handled" do
      assert :not_handled =
               HuagaiYanlian.run(conn("guanwai:huagai"), params("guanwai:huagai", "force"))

      assert :not_handled =
               TiyunYanlian.run(conn("guanwai:tiyun"), params("city:kedian", "daojian-guizhen"))
    end
  end

  describe "六重门槛 + random(10)==1" do
    test "主技能不足 250 → :not_handled（放行全局 yanlian）" do
      c = conn("guanwai:huagai", main_skill: 249)
      assert :not_handled = HuagaiYanlian.run(c, params("guanwai:huagai", "daojian-guizhen"))
    end

    test "性格不符 → :not_handled" do
      c = conn("guanwai:huagai", alignment: "狡黠多变")
      assert :not_handled = HuagaiYanlian.run(c, params("guanwai:huagai", "daojian-guizhen"))
    end

    test "梯云峰接受「国士无双」" do
      c = conn("guanwai:tiyun", alignment: "国士无双")
      result = TiyunYanlian.run(c, params("guanwai:tiyun", "daojian-guizhen"))
      assert output_text(result) == @msg_start <> @msg_tiyun_miss
    end

    test "已会缺失技能 → :not_handled" do
      c = conn("guanwai:huagai", missing_skill: 1)
      assert :not_handled = HuagaiYanlian.run(c, params("guanwai:huagai", "daojian-guizhen"))
    end

    test "未持刀剑 → :not_handled" do
      c = conn("guanwai:huagai", weapon_type: nil)
      assert :not_handled = HuagaiYanlian.run(c, params("guanwai:huagai", "daojian-guizhen"))
    end

    test "shen <= 50000 → :not_handled" do
      c = conn("guanwai:huagai", shen: 50_000)
      assert :not_handled = HuagaiYanlian.run(c, params("guanwai:huagai", "daojian-guizhen"))
    end

    test "random(10) != 1 → :not_handled" do
      c = conn("guanwai:huagai", roll_pass: false)
      assert :not_handled = HuagaiYanlian.run(c, params("guanwai:huagai", "daojian-guizhen"))
    end

    test "learn_now 防重入 → 等你忙完了再说" do
      c = conn("guanwai:huagai", temp: %{"learn_now" => 1})

      assert output_text(HuagaiYanlian.run(c, params("guanwai:huagai", "daojian-guizhen"))) ==
               @msg_busy
    end
  end

  describe "启动与 16 段延时对白" do
    test "华盖峰启动文案 + 置位 learn_now/step 0 + busy 3 + fire 投递事件" do
      result =
        HuagaiYanlian.run(conn("guanwai:huagai"), params("guanwai:huagai", "daojian-guizhen"))

      assert output_text(result) == @msg_start <> @msg_huagai_miss
      character = Helpers.current(result)
      assert character.meta.temp["learn_now"] == 1
      assert character.meta.temp[YanlianStory.step_key("guanwai:huagai")] == 0
      assert character.meta.combat.busy == 3

      assert :ok = YanlianStory.fire(self(), "guanwai:huagai")

      assert_receive %Event{
        topic: "trap/effect",
        data: %{effects: [{:yanlian_step, "guanwai:huagai"}]}
      }
    end

    test "逐段推进 16 段对白，末段授胡家刀法 1 级并清 learn_now" do
      messages = YanlianStory.config("guanwai:huagai").messages
      assert length(messages) == 16

      c =
        conn("guanwai:huagai")
        |> Helpers.render_to_player(@msg_start)

      c =
        Enum.reduce(0..15, c, fn idx, acc ->
          step_conn = put_step(acc, "guanwai:huagai", idx)
          YanlianStory.step(step_conn, "guanwai:huagai")
        end)

      assert output_text(c) == @msg_start <> Enum.join(messages)
      assert Helpers.current(c).meta.stats.skills["hujia-daofa"] == 1
      refute Helpers.current(c).meta.temp["learn_now"]
      refute Helpers.current(c).meta.temp[YanlianStory.step_key("guanwai:huagai")]
      assert Helpers.current(c).meta.combat.busy == 3
    end

    test "梯云峰末段授苗家剑法 1 级，且 16 段文案与华盖峰不同" do
      huagai = YanlianStory.config("guanwai:huagai").messages
      tiyun = YanlianStory.config("guanwai:tiyun").messages
      assert length(tiyun) == 16
      assert Enum.at(huagai, 4) != Enum.at(tiyun, 4)
      assert List.last(tiyun) == "你学会了「苗家剑法」！\n\n"

      c =
        Enum.reduce(0..15, conn("guanwai:tiyun"), fn idx, acc ->
          YanlianStory.step(put_step(acc, "guanwai:tiyun", idx), "guanwai:tiyun")
        end)

      assert Helpers.current(c).meta.stats.skills["miaojia-jian"] == 1
    end

    test "玩家已离开房间或 learn_now 未置位 → step 安全跳过" do
      c = put_step(conn("city:kedian"), "guanwai:huagai", 0)
      assert YanlianStory.step(c, "guanwai:huagai") == c
      assert output_text(YanlianStory.step(conn("guanwai:huagai"), "guanwai:huagai")) == ""
    end
  end

  defp put_step(conn, room_id, idx) do
    character = Helpers.current(conn)
    temp = Map.put(character.meta.temp, "learn_now", 1)
    temp = Map.put(temp, YanlianStory.step_key(room_id), idx)
    put_character(conn, %{character | meta: %{character.meta | temp: temp}})
  end

  defp conn(room_id, opts \\ []) do
    main_skill = Keyword.get(opts, :main_skill, 250)
    missing_skill = Keyword.get(opts, :missing_skill, 0)
    alignment = Keyword.get(opts, :alignment, "光明磊落")
    weapon_type = Keyword.get(opts, :weapon_type, "sword")
    shen = Keyword.get(opts, :shen, 60_000)
    roll_pass = Keyword.get(opts, :roll_pass, true)
    temp = Keyword.get(opts, :temp, %{})

    skills = %{
      "miaojia-jian" => if(room_id == "guanwai:huagai", do: main_skill, else: 0),
      "hujia-daofa" => if(room_id == "guanwai:tiyun", do: main_skill, else: 0)
    }

    skills =
      if missing_skill > 0 do
        Map.put(
          skills,
          if(room_id == "guanwai:huagai", do: "hujia-daofa", else: "miaojia-jian"),
          missing_skill
        )
      else
        skills
      end

    combat = %Combat{
      equipped: if(is_nil(weapon_type), do: %{}, else: %{weapon: %{skill_type: weapon_type}})
    }

    character = %Kalevala.Character{
      id: "player:yanlian_test",
      name: "测试者",
      pid: self(),
      room_id: room_id,
      meta: %PlayerMeta{
        temp: temp,
        stats: %Stats{skills: skills, shen: shen},
        combat: combat,
        env: %{"character" => alignment}
      },
      inventory: []
    }

    private =
      %Private{channel_changes: []}
      |> Map.put(:yanlian_roll_pass, roll_pass)

    %Conn{character: character, private: private, output: []}
  end

  defp params(room_id, arg), do: %{verb: "yanlian", trailing: arg, room_id: room_id}

  defp output_text(conn), do: Enum.map_join(conn.output, & &1.data)
end
