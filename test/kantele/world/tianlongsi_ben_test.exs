defmodule Kantele.World.TianlongsiBenTest do
  @moduledoc """
  #916 枯荣 recognize_apprentice（低声望劝善 / 文盲 / 不会该技能 / 首会 mark）
  与 #917 四僧 accept_hit/kill 委托枯荣 start_fight。
  """

  use ExUnit.Case, async: false

  alias Kantele.Character.Stats
  alias Kantele.SectMaster

  @ben ["tianlongsi_bencan", "tianlongsi_benguan", "tianlongsi_benxiang", "tianlongsi_benyin"]

  setup_all do
    world = Kantele.World.TestWorld.load()
    zone = Enum.find(world.zones, &(&1.id == "clone_lib"))

    kurong =
      zone.characters
      |> values()
      |> Enum.find(&(&1.id == "clone_lib:tianlongsi_kurong"))

    {:ok, zone: zone, kurong: kurong}
  end

  defp values(%{} = map), do: Map.values(map)
  defp values(list) when is_list(list), do: list
  defp values(_), do: []

  defp teacher(recognize, skills) do
    %{
      name: "枯荣大师",
      meta: %{
        family: %{name: "大理段家"},
        teach: %{family: "大理段家", recognize: recognize},
        stats: %Stats{skills: skills}
      }
    }
  end

  defp student(opts \\ []) do
    %{
      meta: %{
        family: Keyword.get(opts, :family, %{}),
        stats: %Stats{shen: Keyword.get(opts, :shen, 0), skills: %{}},
        marks: Keyword.get(opts, :marks, %{})
      }
    }
  end

  describe "#916 枯荣 recognize 配置" do
    test "UCL 逐字段解析", %{kurong: kurong} do
      r = kurong.meta.teach.recognize

      assert is_map(r)
      assert r.shen_warn_below == -5000
      assert r.shen_warn_msg == "你虽魔性太重，但是佛门广大，老衲奉劝施主以后还是多多向善。"
      assert r.literate_deny == "抱歉，想学文化请去找教书先生。"
      assert r.unknown_skill_deny == "嘿嘿，老僧不会，你另请高明吧。"
      assert r.allowed_skills == ["lamaism", "buddhism"]
      assert r.wrong_skill_deny == "做人不要一味凶猛好杀，尽学一些杀伤人命的武技。"
      assert r.first_meet_mark == "mark/枯荣"
      assert r.first_meet_say == "枯荣大师点了点头，说道：好，我就和你谈谈一些佛法方面的体会。"
    end
  end

  describe "#916 recognize 判定" do
    setup %{kurong: kurong} do
      %{r: kurong.meta.teach.recognize}
    end

    test "首次学 buddhism：放行并置 mark/枯荣 + 首会台词", %{r: r} do
      t = teacher(r, %{"literate" => 260, "buddhism" => 260})
      s = student(shen: 0)

      assert {:unlock, text, "mark/枯荣"} = SectMaster.teachable?(t, s, "buddhism")
      assert text =~ "好，我就和你谈谈一些佛法方面的体会"
    end

    test "已持 mark/枯荣：静默放行（nil）", %{r: r} do
      t = teacher(r, %{"buddhism" => 260})
      s = student(marks: %{"mark/枯荣" => 1})

      assert SectMaster.teachable?(t, s, "buddhism") == :ok
    end

    test "低声望：非阻断劝善前缀（即使放行也先说）", %{r: r} do
      t = teacher(r, %{"buddhism" => 260})
      s = student(shen: -6000, marks: %{"mark/枯荣" => 1})

      assert {:unlock, text, nil} = SectMaster.teachable?(t, s, "buddhism")
      assert text =~ "你虽魔性太重"
    end

    test "文盲：拒教并带劝善前缀", %{r: r} do
      t = teacher(r, %{"literate" => 260})
      s = student(shen: -6000)

      assert {:error, msg} = SectMaster.teachable?(t, s, "literate")
      assert msg =~ "你虽魔性太重"
      assert msg =~ "想学文化请去找教书先生"
    end

    test "不会该技能：老僧不会", %{r: r} do
      t = teacher(r, %{"literate" => 260})
      s = student()

      assert {:error, msg} = SectMaster.teachable?(t, s, "nonexistent-skill")
      assert msg =~ "老僧不会"
    end

    test "非佛学技能：做人不要一味凶猛好杀", %{r: r} do
      t = teacher(r, %{"literate" => 260, "force" => 300})
      s = student()

      assert {:error, msg} = SectMaster.teachable?(t, s, "force")
      assert msg =~ "做人不要一味凶猛好杀"
    end
  end

  describe "#917 四僧 engage 配置" do
    test "四僧 fight 拒绝 + hit/kill 委托枯荣", %{zone: zone} do
      chars = zone.characters |> values() |> Map.new(&{&1.id, &1})

      for key <- @ben do
        c = chars["clone_lib:" <> key]
        assert c, "缺少 #{key}"

        assert c.meta.engage[:fight].accept == false
        assert c.meta.engage[:fight].msg == "善哉！善哉！施主何出此言？"

        hit = c.meta.engage[:hit]
        assert hit.accept == true
        assert hit.start_fight_via.npc == "kurong"
        assert hit.start_fight_via.say == "枯荣大师！这{rude}打上门来了！"

        kill = c.meta.engage[:kill]
        assert kill.accept == true
        assert kill.start_fight_via.npc == "kurong"
        assert kill.start_fight_via.say == "枯荣大师！这{rude}妄图行凶，强抢剑谱！"
      end
    end
  end
end
