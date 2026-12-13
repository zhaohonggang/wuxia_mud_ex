defmodule Kantele.Character.ExpellCommand do
  @moduledoc """
  逐出师门命令：`expell|kaichu <某人>`（LPC `cmds/skill/expell.c`）。

  师父（玩家）把同房间的玩家弟子逐出师门。命令本身只把目标名交给房间，
  资格校验、广播与惩罚分别在 `Kantele.World.Room.ExpellRequestEvent`
  与 `Kantele.Character.ExpellEvent` 中完成。
  """

  use Kalevala.Character.Command

  def run(conn, %{"name" => name}) do
    conn
    |> event("family/expell", %{name: name})
    |> assign(:prompt, false)
  end
end

defmodule Kantele.Character.ExpellEvent do
  @moduledoc """
  逐出师门的玩家侧落地（对应 LPC `expell.c` 对 `ob` 的副作用序列）。

  顺序严格按 LPC：

      ob->skill_expell_penalty();
      ob->add("detach/times", 1);
      ob->add("detach/" + ob->query("family/family_name"), 1);
      ob->delete("family");
      ob->set("title", "普通百姓");
      ob->unconcious();

  `skill_expell_penalty` 用 `Kantele.Combat.Skills.skill_expell_penalty/2`
  的精确版：知识/技术类保留，能 enable parry/dodge/throwing/force 的 martial
  删除，其余 martial 压回 100，未注册技能删除；同时清空映射/准备表。
  """

  use Kalevala.Character.Event

  import Kalevala.Character.Conn

  alias Kantele.Character.CommandView
  alias Kantele.Character.ResearchCommand
  alias Kantele.Character.Family
  alias Kantele.Character.Records
  alias Kantele.Combat.Skills
  alias Kantele.Feature.Damage

  @special_guards ~w(parry dodge throwing force)

  def expell_apply(conn, %{data: data}) do
    character = conn.character
    stats = character.meta.stats
    family_name = Map.get(data, :family_name) || Family.name(character.meta.family)

    penalty_meta = penalty_meta(stats.skills || %{})

    stats = %{
      stats
      | skills: Skills.skill_expell_penalty(stats.skills || %{}, penalty_meta),
        mapped: %{},
        prepared: %{}
    }

    env = Map.get(character.meta, :env) || %{}
    detach = if is_map(env[:detach]), do: env[:detach], else: Map.get(env, "detach") || %{}

    times =
      case Map.get(detach, :times) || Map.get(detach, "times") do
        n when is_integer(n) -> n + 1
        _ -> 1
      end

    family_times =
      case Map.get(detach, family_name) do
        n when is_integer(n) -> n + 1
        _ -> 1
      end

    env =
      Map.put(env, :detach, detach |> Map.put(:times, times) |> Map.put(family_name, family_times))

    meta =
      character.meta
      |> Map.put(:family, nil)
      |> Map.put(:title, "普通百姓")
      |> Map.put(:stats, stats)
      |> Map.put(:env, env)

    character = %{character | meta: meta}

    {:ok, character} = Damage.unconcious(character)
    Records.save(character)

    conn
    |> put_character(character)
    |> render(CommandView, "text", %{text: "\n你被师父开革出师门了！\n"})
    |> prompt(CommandView, "prompt", %{})
  end

  # 从技能注册表推导 skill_expell_penalty/2 所需元数据：
  # 知识/技术类沿用 ResearchCommand 的 LPC type() 表；guards 从 valid_enable/1 读。
  defp penalty_meta(skills) do
    base =
      Map.new(Skills.all(), fn {id, module} ->
        type = if ResearchCommand.knowledge_or_technic?(id), do: "knowledge", else: "martial"

        guards =
          Enum.filter(@special_guards, fn usage ->
            function_exported?(module, :valid_enable, 1) and module.valid_enable(usage)
          end)

        {id, %{type: type, guards: guards}}
      end)

    missing =
      skills
      |> Map.keys()
      |> Enum.reject(&Map.has_key?(base, &1))
      |> Map.new(&{&1, %{missing: true}})

    Map.merge(base, missing)
  end
end
