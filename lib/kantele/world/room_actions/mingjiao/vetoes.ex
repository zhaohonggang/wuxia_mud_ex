defmodule Kantele.World.RoomActions.Mingjiao.Vetoes do
  @moduledoc """
  明教区 `valid_leave` 拦阻（经 `Kantele.World.Room.check_exit_vetoes/4` 调用）：

  - `huangtulu2`：大汉把守 `in`
  - `lhqhoumen`：拓跋把守 `northup`（非明教）
  - `mjtianmen1`：天字门 `in` 限男性
  - `shanmen`：冷谦收缴兵刃（`westup`）
  - `square`：五散人把守总舵广场（非明教且非 `south`）
  - `shanlu3`：攀悬天崖 `up` 三次轻功掷骰（30/50/80）
  - `gebitan3`：戈壁迷路 `north` 随机转送 `gebitan1..5`
  - `jmqjiguan`：巨木旗机关 `west`/`east` 步数（明教 1 步、其余 10 步）
  - `donglu`：非玩家不可 `north`（ex 中均为玩家，恒放行）
  """

  alias Kantele.Character.Stats

  @five_scatter ["peng yinyu", "zhang zhong", "shuo bude", "leng qian", "zhou dian"]
  @steps_key "mingjiao/steps"

  def check(%{id: "mingjiao:huangtulu2"}, context, _mover, "in") do
    if npc_present?(context, ["da han"]) do
      {:deny, "大汉拦住你说：此处乃明教重地，只有教主才能入内。\n"}
    else
      :allow
    end
  end

  def check(%{id: "mingjiao:lhqhoumen"}, context, mover, "northup") do
    if family_of(mover) != "明教" and npc_present?(context, ["tuoba"]) do
      {:deny, "拓跋拦住你说：此处乃明教重地，请止步。\n"}
    else
      :allow
    end
  end

  def check(%{id: "mingjiao:mjtianmen1"}, _context, mover, "in") do
    if gender_of(mover) != "男性" do
      {:deny, "请你自重，以免不测！\n"}
    else
      :allow
    end
  end

  def check(%{id: "mingjiao:shanmen"}, context, mover, "westup") do
    # LPC 原文 `(family != "明教" || family != "武当派")` 恒真，忠实保留；
    # 还需玩家装备了带 weapon_prop 的兵刃。
    if (family_of(mover) != "明教" or family_of(mover) != "武当派") and
         wielded_weapon?(mover) do
      check_shanmen_weapons(context)
    else
      :allow
    end
  end

  def check(%{id: "mingjiao:square"}, context, mover, dir) when dir != "south" do
    if family_of(mover) != "明教" and Enum.any?(@five_scatter, &npc_present?(context, [&1])) do
      {:deny, "明教五散人拦住你说：此处乃明教重地，请止步。\n"}
    else
      :allow
    end
  end

  def check(%{id: "mingjiao:shanlu3"}, _context, mover, "up") do
    stats = Map.get(Map.get(mover, :meta, %{}), :stats) || %{}
    dodge = Stats.skill(stats, "dodge")
    roll = fn -> if dodge > 0, do: :rand.uniform(dodge) - 1, else: 0 end

    cond do
      roll.() <= 30 ->
        {:deny, "你使劲儿一蹦，离石顶还有数丈远就掉了下来，摔的鼻青脸肿。\n"}

      roll.() <= 50 ->
        {:deny, "你奋力一跃，却离石顶还有一丈多远，看来是白费力气。\n"}

      roll.() <= 80 ->
        {:deny, "你纵身而起，离石顶只差一点点了，再加把劲。\n"}

      true ->
        :allow
    end
  end

  def check(%{id: "mingjiao:gebitan3"}, _context, _mover, "north") do
    {:redirect, "", "mingjiao:gebitan#{:rand.uniform(5)}"}
  end

  def check(%{id: "mingjiao:jmqjiguan"}, _context, mover, dir)
      when dir in ["west", "east"] do
    # LPC 用 `me->add_temp("mingjiao/steps", +/-1)` 记在**玩家 temp** 上，
    # 不是房间 state（否则所有玩家共用一个计数器）。
    delta = if dir == "west", do: 1, else: -1
    steps = player_steps(mover) + delta
    total_steps = if family_of(mover) == "明教", do: 1, else: 10

    cond do
      steps == total_steps ->
        {:redirect, "你走了半天，终于走到神木。真累! \n", "mingjiao:jmqshenmu",
         effects: [{:delete_temp, @steps_key}]}

      steps == -total_steps ->
        {:redirect, "你走了半天，终于走出了巨木旗机关。\n", "mingjiao:jmqshulin6",
         effects: [{:delete_temp, @steps_key}]}

      true ->
        {:allow, effects: [{:add_temp, @steps_key, delta}]}
    end
  end

  def check(_room, _context, _mover, _dir), do: :allow

  defp check_shanmen_weapons(context) do
    if npc_present?(context, ["leng qian"]) do
      {:deny, "冷谦拦住你说道：这位请放下兵刃。我教教规严厉，外客不得持兵刃上山。请见谅。\n"}
    else
      :allow
    end
  end

  defp wielded_weapon?(mover) do
    case get_in(Map.get(mover, :meta, %{}), [:combat, :equipped, :weapon]) do
      nil -> false
      _ -> true
    end
  end

  defp npc_present?(context, wanted) do
    Enum.any?(Map.get(context, :characters) || [], fn c ->
      name = Map.get(c, :name)
      aliases = aliases_of(c)
      living? = not Map.get(Map.get(Map.get(c, :meta, %{}), :combat, %{}), :dead, false)

      living? and (name in wanted or Enum.any?(wanted, &(&1 in aliases)))
    end)
  end

  defp aliases_of(character) do
    meta = Map.get(character, :meta, %{})
    raw = Map.get(meta, :aliases) || []
    List.wrap(raw) |> Enum.map(&to_string/1)
  end

  defp player_steps(mover) do
    meta = Map.get(mover, :meta, %{}) || %{}
    temp = Map.get(meta, :temp, %{}) || %{}
    Map.get(temp, @steps_key) || Map.get(temp, :"mingjiao/steps") || 0
  end

  defp family_of(mover) do
    meta = Map.get(mover, :meta, %{})
    env = Map.get(meta, :env, %{}) || %{}

    Map.get(env, "family/family_name") || Map.get(env, :family_name) ||
      case Map.get(meta, :family) do
        %{family_name: name} -> name
        name when is_binary(name) -> name
        _ -> nil
      end
  end

  defp gender_of(mover) do
    meta = Map.get(mover, :meta, %{})
    env = Map.get(meta, :env, %{}) || %{}
    Map.get(env, :gender) || Map.get(env, "gender") || Map.get(meta, :gender) || "男性"
  end
end
