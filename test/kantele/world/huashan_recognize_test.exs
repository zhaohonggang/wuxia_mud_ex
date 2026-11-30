defmodule Kantele.World.HuashanRecognizeTest do
  @moduledoc """
  #738/#741 华山与关外胡家 recognize_apprentice 定向测试。

  数据来源：LPC `kungfu/class/huashan/feng.c:148-251`、`linghu.c:90-108`、
  `hu/cheng.c:49-84`。覆盖：

    1. UCL `teach.recognize` 块经 Loader 落位的形状（profile/白名单/标记/int 分档/性格表）；
    2. 风清扬：已授标记放行、一次性拒绝、性格三分支、侠义/威望上界、int 30/35/39 分档、
       剑法 100 门槛、int<39 的三分支、授予独孤九剑（写标记 + martial-cognize 副作用）；
    3. 令狐冲：三技能白名单、已持标记静默、首授台词含技能中文名。
  """

  use ExUnit.Case, async: true

  alias Kantele.SectMaster
  alias Kantele.World.Loader

  setup_all do
    %{world: Loader.load()}
  end

  defp npc(world, alias_key) do
    Enum.find(world.characters, fn c ->
      Enum.any?(c.meta.aliases || [], &(&1 == alias_key))
    end)
  end

  defp student(overrides) do
    base = %{
      meta: %{
        family: %{name: "武当派"},
        stats: %{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}},
        marks: %{},
        temp: %{}
      }
    }

    Map.merge(base, overrides)
  end

  defp with_stats(stats_overrides) do
    student(%{meta: %{family: %{name: "武当派"}, stats: stats_overrides, marks: %{}, temp: %{}}})
  end

  describe "风清扬 recognize 数据落位" do
    test "UCL recognize 块齐全", %{world: world} do
      rec = npc(world, "huashan_feng").meta.teach.recognize

      assert rec.profile == "huashan_feng"
      assert rec.allowed_skills == ["sword", "dugu-jiujian"]
      assert rec.sword_mark == "can_learn/feng/sword"
      assert rec.dugu_mark == "can_learn/feng/dugu-jiujian"
      assert rec.once_temp == "have_asked_feng"
      assert rec.min_shen == -100_000 and rec.max_shen == 100_000
      assert rec.max_weiwang == 10_000
      assert rec.min_int == 39
      assert rec.min_skill == "sword" and rec.min_skill_level == 100
      assert [{30, "你这个呆头鹅，忒笨了点，走吧。"}, {35, tier35}] = rec.int_tiers
      assert tier35 =~ "小聪明"
      assert rec.character_deny["阴险奸诈"] =~ "不想死的就给我滚"
      assert rec.character_deny["光明磊落"] =~ "不适合练习这套剑法"
      assert rec.improve_skills == ["martial-cognize"]
    end

    test "令狐冲 recognize 数据落位", %{world: world} do
      rec = npc(world, "huashan_linghu").meta.teach.recognize

      assert rec.profile == "huashan_linghu"
      assert rec.allowed_skills == ["tanqin-jifa", "xiaoao-jianghu", "qingxin-pushan"]
      assert rec.mark_prefix == "can_learn/linghu/"
      assert rec.skill_names["tanqin-jifa"] == "弹琴技法"
    end
  end

  describe "风清扬 recognize 门控" do
    setup %{world: world} do
      %{feng: npc(world, "huashan_feng")}
    end

    test "已授独孤九剑 + 白名单技能 → 放行", %{feng: feng} do
      s = student(%{meta: %{family: %{name: "武当派"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}}, marks: %{"can_learn/feng/dugu-jiujian" => 1}, temp: %{}}})
      assert SectMaster.teachable?(feng, s, "sword") == :ok
    end

    test "已授独孤九剑 + 白名单外技能 → 我只懂剑法", %{feng: feng} do
      s = student(%{meta: %{family: %{name: "武当派"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}}, marks: %{"can_learn/feng/dugu-jiujian" => 1}, temp: %{}}})
      assert {:error, msg} = SectMaster.teachable?(feng, s, "force")
      assert msg =~ "我只懂剑法"
    end

    test "已授基本剑法 + 求其它技能 → 少跟我啰嗦", %{feng: feng} do
      s = student(%{meta: %{family: %{name: "武当派"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}}, marks: %{"can_learn/feng/sword" => 1}, temp: %{}}})
      assert {:error, msg} = SectMaster.teachable?(feng, s, "force")
      assert msg =~ "少跟我啰嗦"
      assert SectMaster.teachable?(feng, s, "sword") == :ok
    end

    test "已置 have_asked_feng → 还不快滚", %{feng: feng} do
      s = student(%{meta: %{family: %{name: "武当派"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}}, marks: %{}, temp: %{"have_asked_feng" => 1}}})
      assert {:error, msg} = SectMaster.teachable?(feng, s, "sword")
      assert msg =~ "还不快滚"
    end

    test "性格阴险奸诈 → 拒绝并置 temp", %{feng: feng} do
      s = student(%{meta: %{family: %{name: "武当派"}, character: "阴险奸诈", stats: %{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}}, marks: %{}, temp: %{}}})
      assert {:refuse, msg, effects} = SectMaster.teachable?(feng, s, "sword")
      assert msg =~ "不想死的就给我滚"
      assert effects == [{:set_temp, "have_asked_feng", 1}]
    end

    test "性格光明磊落 → 天性不坏", %{feng: feng} do
      s = student(%{meta: %{family: %{name: "武当派"}, character: "光明磊落", stats: %{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}}, marks: %{}, temp: %{}}})
      assert {:refuse, msg, _} = SectMaster.teachable?(feng, s, "sword")
      assert msg =~ "天性不坏"
    end

    test "侠义越界 / 威望过高 → 不和成名人士打交道", %{feng: feng} do
      high_shen = with_stats(%{shen: 200_000, weiwang: 0, int: 40, skills: %{"sword" => 150}})
      assert {:refuse, msg, _} = SectMaster.teachable?(feng, high_shen, "sword")
      assert msg =~ "不和成名人士"

      high_wang = with_stats(%{shen: 0, weiwang: 20_000, int: 40, skills: %{"sword" => 150}})
      assert {:refuse, msg2, _} = SectMaster.teachable?(feng, high_wang, "sword")
      assert msg2 =~ "不和成名人士"
    end

    test "int 分档：25 → 呆头鹅；32 → 小聪明", %{feng: feng} do
      low = with_stats(%{shen: 0, weiwang: 0, int: 25, skills: %{"sword" => 150}})
      assert {:refuse, msg, _} = SectMaster.teachable?(feng, low, "sword")
      assert msg =~ "呆头鹅"

      mid = with_stats(%{shen: 0, weiwang: 0, int: 32, skills: %{"sword" => 150}})
      assert {:refuse, msg2, _} = SectMaster.teachable?(feng, mid, "sword")
      assert msg2 =~ "小聪明"
    end

    test "剑法不足 100 → 对剑法理解太差", %{feng: feng} do
      s = with_stats(%{shen: 0, weiwang: 0, int: 36, skills: %{"sword" => 50}})
      assert {:error, msg} = SectMaster.teachable?(feng, s, "sword")
      assert msg =~ "对剑法的理解"
    end

    test "int 36 三分支：sword 授标记 / 其它拒 / 独孤九剑差之甚远", %{feng: feng} do
      s = with_stats(%{shen: 0, weiwang: 0, int: 36, skills: %{"sword" => 150}})

      assert {:unlock, msg, "can_learn/feng/sword"} = SectMaster.teachable?(feng, s, "sword")
      assert msg =~ "教你一点关于剑法"

      assert {:error, m2} = SectMaster.teachable?(feng, s, "force")
      assert m2 =~ "找别的师傅"

      assert {:error, m3} = SectMaster.teachable?(feng, s, "dugu-jiujian")
      assert m3 =~ "差之甚远"
    end

    test "int 40 + 白名单技能 → 授予独孤九剑（标记 + improve_skill）", %{feng: feng} do
      s = with_stats(%{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}})

      assert {:unlock, msg, "can_learn/feng/dugu-jiujian", effects} =
               SectMaster.teachable?(feng, s, "dugu-jiujian")

      assert msg =~ "独孤九剑"
      assert effects == [{:improve_skill, "martial-cognize", 1}]
    end

    test "int 40 + 白名单外技能 → 我只懂剑法", %{feng: feng} do
      s = with_stats(%{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150}})
      assert {:error, msg} = SectMaster.teachable?(feng, s, "force")
      assert msg =~ "我只懂剑法"
    end
  end

  describe "程灵素 recognize 门控（#738 关外胡家）" do
    setup %{world: world} do
      %{cheng: npc(world, "hu_cheng")}
    end

    test "UCL recognize 块齐全", %{cheng: cheng} do
      rec = cheng.meta.teach.recognize

      assert rec.profile == "hu_cheng"
      assert rec.require_family == "关外胡家"
      assert rec.allowed_skills == ["poison", "dispel-poison", "medical", "yaowang-miaoshu"]
      assert rec.once_temp == "can_learn/cheng/poison"
      assert rec.min_shen == 0
    end

    test "非本家 → 你是谁", %{cheng: cheng} do
      s = student(%{meta: %{family: %{name: "武当派"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{}}, marks: %{}, temp: %{}}})
      assert {:error, msg} = SectMaster.teachable?(cheng, s, "poison")
      assert msg =~ "你是谁"
    end

    test "白名单外技能 → 只会毒功和医术", %{cheng: cheng} do
      s = student(%{meta: %{family: %{name: "关外胡家"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{}}, marks: %{}, temp: %{}}})
      assert {:error, msg} = SectMaster.teachable?(cheng, s, "sword")
      assert msg =~ "毒功和医术"
    end

    test "负侠义 → 不能教你", %{cheng: cheng} do
      s = student(%{meta: %{family: %{name: "关外胡家"}, stats: %{shen: -1, weiwang: 0, int: 40, skills: %{}}, marks: %{}, temp: %{}}})
      assert {:error, msg} = SectMaster.teachable?(cheng, s, "poison")
      assert msg =~ "邪路"
    end

    test "首次求艺 → 首授台词 + 置 temp", %{cheng: cheng} do
      s = student(%{meta: %{family: %{name: "关外胡家"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{}}, marks: %{}, temp: %{}}})
      assert {:unlock, msg, nil, [{:set_temp, "can_learn/cheng/poison", 1}]} =
               SectMaster.teachable?(cheng, s, "poison")

      assert msg =~ "看在胡斐的面子上"
    end

    test "已置 temp → 静默放行（recognize 不再拦截）", %{cheng: cheng} do
      s = student(%{meta: %{family: %{name: "关外胡家"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{}}, marks: %{}, temp: %{"can_learn/cheng/poison" => 1}}})

      # 本测试只验 recognize 首授门不再拦截：同门非嫡传随后由既有的
      # Master.prevent_learn? 拦下（与 recognize 无关，属既有授艺链）。
      assert {:error, msg} = SectMaster.teachable?(cheng, s, "poison")
      assert msg =~ "你已入别派"
    end
  end

  describe "风清扬 no_teach 闭包（#739 teach_lonely_sword）" do
    setup %{world: world} do
      %{feng: npc(world, "huashan_feng")}
    end

    defp dugu_student(dugu_level, temp) do
      student(%{
        meta: %{
          family: %{name: "武当派"},
          stats: %{shen: 0, weiwang: 0, int: 40, skills: %{"sword" => 150, "dugu-jiujian" => dugu_level}},
          marks: %{"can_learn/feng/dugu-jiujian" => 1},
          temp: temp
        }
      })
    end

    test "UCL 闭包配置落位", %{feng: feng} do
      check = feng.meta.teach.no_teach_check["dugu-jiujian"]

      assert check.profile == "feng_lonely_sword"
      assert check.max_level == 100
      assert check.maxed_once_temp == "feng_has_told"
      assert check.first_temp == "learnd_lonely_sword"
    end

    test "独孤九剑 >100 首次 → 靠自己勤练 + 置 feng_has_told", %{feng: feng} do
      s = dugu_student(120, %{})

      assert {:refuse, msg, [{:set_temp, "feng_has_told", 1}]} =
               SectMaster.teachable?(feng, s, "dugu-jiujian")

      assert msg =~ "靠自己勤练"
    end

    test "独孤九剑 >100 且已置 feng_has_told → 你自己好好练吧", %{feng: feng} do
      s = dugu_student(120, %{"feng_has_told" => 1})

      assert {:error, msg} = SectMaster.teachable?(feng, s, "dugu-jiujian")
      assert msg =~ "你自己好好练吧"
    end

    test "独孤九剑 <=100 首次 → 两句台词 + 置 learnd_lonely_sword", %{feng: feng} do
      s = dugu_student(50, %{})

      assert {:unlock, msg, nil, [{:set_temp, "learnd_lonely_sword", 1}]} =
               SectMaster.teachable?(feng, s, "dugu-jiujian")

      assert msg =~ "重在剑意"
      assert msg =~ "不可拘泥于形式"
    end

    test "独孤九剑 <=100 且已置 learnd_lonely_sword → 静默放行", %{feng: feng} do
      s = dugu_student(50, %{"learnd_lonely_sword" => 1})

      assert SectMaster.teachable?(feng, s, "dugu-jiujian") == :ok
    end
  end

  describe "胡斐 no_teach 条件解锁（#739 hufei.c 闭包）" do
    setup %{world: world} do
      %{hufei: npc(world, "hu_hufei")}
    end

    defp hufei_student(exp, marks \\ %{}) do
      student(%{
        meta: %{
          family: %{name: "武当派"},
          stats: %{shen: 0, weiwang: 0, int: 40, combat_exp: exp, skills: %{}},
          marks: marks,
          temp: %{}
        }
      })
    end

    test "UCL 三门条件解锁落位", %{hufei: hufei} do
      unlocks = hufei.meta.teach.no_teach_unlock

      assert unlocks["baisheng-daofa"].mark == "can_learn/hufei/baisheng-daofa"
      assert unlocks["baisheng-daofa"].min_exp == 100_000
      assert unlocks["hujia-daofa"].min_exp == 400_000
      assert unlocks["sixiang-bufa"].min_exp == 50_000
    end

    test "四象步法 exp 未严格超过 50000 → 逐字拒绝", %{hufei: hufei} do
      s = hufei_student(50_000)
      assert {:error, msg} = SectMaster.teachable?(hufei, s, "sixiang-bufa")
      assert msg =~ "过于艰深"
    end

    test "四象步法 exp > 50000 → 解锁并回台词 + 落标记", %{hufei: hufei} do
      s = hufei_student(50_001)

      assert {:unlock, msg, "can_learn/hufei/sixiang-bufa"} =
               SectMaster.teachable?(hufei, s, "sixiang-bufa")

      assert msg =~ "传你四象步法"
    end

    test "百胜刀法 exp 100000 未严格超过 → 拒绝", %{hufei: hufei} do
      s = hufei_student(100_000)
      assert {:error, msg} = SectMaster.teachable?(hufei, s, "baisheng-daofa")
      assert msg =~ "功力太浅"
    end

    test "已持标记 → 静默放行（不再写标记）", %{hufei: hufei} do
      s = hufei_student(0, %{"can_learn/hufei/hujia-daofa" => 1})

      assert {:unlock, _msg, nil} = SectMaster.teachable?(hufei, s, "hujia-daofa")
    end
  end

  describe "阿大 recognize 门控（#990 丐帮）" do
    setup %{world: world} do
      %{ada: npc(world, "gaibang_ada")}
    end

    defp gb_student(family, temp \\ %{}, skills \\ %{}) do
      student(%{
        meta: %{
          family: family,
          stats: %{shen: 0, weiwang: 0, int: 40, skills: skills},
          marks: %{},
          temp: temp
        }
      })
    end

    test "UCL recognize 块齐全", %{ada: ada} do
      rec = ada.meta.teach.recognize

      assert rec.profile == "gaibang_ada"
      assert rec.require_family == "丐帮"
      assert rec.require_master_ids == ["ma dayuan", "hong qigong"]
      assert rec.or_min_beggarlvl == 7
      assert rec.allowed_skills == ["sword", "guanri-jian", "pichen-jian"]
      assert rec.max_skill_levels["sword"] == 179
      assert rec.once_temp == "can_learn/ada"
    end

    test "非丐帮 → 滚开", %{ada: ada} do
      s = gb_student(%{name: "武当派", beggarlvl: 9})
      assert {:error, msg} = SectMaster.teachable?(ada, s, "sword")
      assert msg =~ "滚开"
    end

    test "非马大元/洪七公弟子且 beggarlvl<7 → 你还不配", %{ada: ada} do
      s = gb_student(%{name: "丐帮", beggarlvl: 6, master_id: "someone"})
      assert {:error, msg} = SectMaster.teachable?(ada, s, "sword")
      assert msg =~ "你还不配"
    end

    test "beggarlvl>=7 通过师父/袋数 OR 门", %{ada: ada} do
      s = gb_student(%{name: "丐帮", beggarlvl: 7}, %{}, %{"sword" => 50})
      assert {:unlock, msg, nil, [{:set_temp, "can_learn/ada", 1}]} =
               SectMaster.teachable?(ada, s, "sword")

      assert msg =~ "也罢"
    end

    test "马大元弟子低袋数也可（OR 门）", %{ada: ada} do
      s = gb_student(%{name: "丐帮", beggarlvl: 0, master_id: "ma dayuan"}, %{}, %{"sword" => 50})
      assert {:unlock, _msg, nil, _effects} = SectMaster.teachable?(ada, s, "sword")
    end

    test "白名单外技能 → 只会两手剑法", %{ada: ada} do
      s = gb_student(%{name: "丐帮", beggarlvl: 7}, %{}, %{"sword" => 50})
      assert {:error, msg} = SectMaster.teachable?(ada, s, "force")
      assert msg =~ "两手剑法"
    end

    test "基本剑法 >179 → 够了", %{ada: ada} do
      s = gb_student(%{name: "丐帮", beggarlvl: 7}, %{}, %{"sword" => 180})
      assert {:error, msg} = SectMaster.teachable?(ada, s, "sword")
      assert msg =~ "够了"
    end

    test "已置 temp can_learn/ada → recognize 不再拦截", %{ada: ada} do
      s = gb_student(%{name: "丐帮", beggarlvl: 7}, %{"can_learn/ada" => 1}, %{"sword" => 50})

      # 同门非嫡传随后由既有 Master.prevent_learn? 拦下（与 recognize 无关）。
      assert {:error, msg} = SectMaster.teachable?(ada, s, "sword")
      assert msg =~ "你已入别派"
    end
  end

  describe "令狐冲 recognize 门控" do
    setup %{world: world} do
      %{linghu: npc(world, "huashan_linghu")}
    end

    test "非琴艺技能 → 逐字拒绝", %{linghu: linghu} do
      s = student(%{meta: %{family: %{name: "武当派"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{}}, marks: %{}, temp: %{}}})
      assert {:error, msg} = SectMaster.teachable?(linghu, s, "sword")
      assert msg =~ "想学点操琴技术"
    end

    test "首次求艺 → 写 can_learn/linghu/<skill> 并回台词", %{linghu: linghu} do
      s = student(%{meta: %{family: %{name: "武当派"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{}}, marks: %{}, temp: %{}}})
      assert {:unlock, msg, "can_learn/linghu/tanqin-jifa"} =
               SectMaster.teachable?(linghu, s, "tanqin-jifa")

      assert msg =~ "弹琴技法"
      assert msg =~ "我就教你一点"
    end

    test "已持标记 → 静默放行", %{linghu: linghu} do
      s = student(%{meta: %{family: %{name: "武当派"}, stats: %{shen: 0, weiwang: 0, int: 40, skills: %{}}, marks: %{"can_learn/linghu/xiaoao-jianghu" => 1}, temp: %{}}})
      assert SectMaster.teachable?(linghu, s, "xiaoao-jianghu") == :ok
    end
  end
end
