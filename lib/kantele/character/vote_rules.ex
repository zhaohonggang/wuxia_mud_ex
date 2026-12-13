defmodule Kantele.Character.VoteRules do
  @moduledoc """
  `vote` 子系统的纯规则（LPC `cmds/std/vote.c` + `cmds/std/vote/{chblk,unchblk}.c`）。

  这里只做「读角色 → 算门槛 / 改 env」；跨进程投递、广播与文案全部由命令层
  与 `Kantele.Character.VoteEvent` 负责。

  ## LPC 对照

  * `vote.c:20` 年龄门：`age < 18 && !wizardp(me)`。
  * `vote.c:23-30` `vote/deprived` 是**时间戳**，满 86400 秒惰性自愈（不是 condition；
    LPC 的 `vote_suspension.c` 全库无调用点）。
  * `vote.c:59-64` 滥用累计 `vote/abuse`，`> 50`（第 51 次）剥夺 24 小时并清零。
  * `vote.c:75-99` `valid_voters()`：在线、有环境、年龄合格、未剥夺者计数。
  * `chblk.c:68-74` 门槛 = 有效票数 / 2，下限 3、`> 10` 取 10，
    且 `mud_age < 86400` 时固定 3。
  * `unchblk.c:64-68` 门槛 = 有效票数 / 2，下限 3、`> 10` 取 15，无新手特例。

  ## 已知差异（不可移植）

  LPC 用 `query_ip_number()` 做「同 IP 一票」校验；EX 侧无 IP 访问器，只保留
  id（EX 里即角色名）维度的「一人一票」。见移植计划 §9.8。
  """

  alias Kantele.Admin.Access
  alias Kantele.Character.Age
  alias Kantele.Character.Presence

  @acts ~w[chblk unchblk]
  @deprived_seconds 86_400
  @newbie_mud_age 86_400
  @abuse_limit 50

  @doc "LPC `/cmds/std/vote/` 下存在的两个动议文件。"
  def acts, do: @acts

  @doc "动议名是否为已实现的 LPC act 文件。"
  def act?(act) when act in @acts, do: true
  def act?(_), do: false

  @doc """
  按 LPC 原式计算通过门槛。

      vv = valid_voters / 2
      if (vv < 3) vv = 3;
      if (vv > 10) vv = 10;   // chblk
      if (vv > 10) vv = 15;   // unchblk
      if (mud_age < 86400) vv = 3; // 仅 chblk
  """
  def threshold("chblk", valid_voters, mud_age) do
    vv = div(valid_voters, 2)
    vv = if vv < 3, do: 3, else: vv
    vv = if vv > 10, do: 10, else: vv

    # LPC query("mud_age") 缺省为 0 → 无 mud_age 的角色同样按新手计。
    mud_age = if is_integer(mud_age), do: mud_age, else: 0

    if mud_age < @newbie_mud_age, do: 3, else: vv
  end

  def threshold("unchblk", valid_voters, _mud_age) do
    vv = div(valid_voters, 2)
    vv = if vv < 3, do: 3, else: vv
    if vv > 10, do: 15, else: vv
  end

  @doc "当前在线有效投票人数量（对应 LPC `valid_voters(me)`）。"
  def valid_voters() do
    Presence.characters()
    |> valid_voters()
  end

  @doc """
  纯函数版 `valid_voters/1`，便于注入角色列表测试。

  LPC 跳过：未入房间（登录 limbo）、`me->visible()` 不可见、未成年非巫师、
  `vote/deprived` 未恢复者。EX 无 `visible()` 建模，故省去该条。
  """
  def valid_voters(characters) when is_list(characters) do
    Enum.count(characters, fn character ->
      in_room? = is_binary(character.room_id) and character.room_id != ""

      age_ok? = Age.age(character) >= 18 or Access.wizardp(character)

      in_room? and age_ok? and not deprived?(character)
    end)
  end

  # ---- meta.env（LPC set/query/delete 的落点，键必须是 atom 才会落盘） ----

  def env(%{meta: %{env: env}}) when is_map(env), do: env
  def env(_character), do: %{}

  @doc "读 vote/chblk 相关的 env 值。"
  def get_env(character, key), do: Map.get(env(character), key)

  @doc "写 env（返回新角色结构体，调用方负责 put_character + save）。"
  def put_env(character, key, value) do
    meta = %{character.meta | env: Map.put(env(character), key, value)}
    %{character | meta: meta}
  end

  @doc "删 env 键。"
  def delete_env(character, key) do
    meta = %{character.meta | env: Map.delete(env(character), key)}
    %{character | meta: meta}
  end

  # ---- 投票权 ----

  @doc "未成年非巫师门（LPC `vote.c:20`）。"
  def underage?(character), do: Age.age(character) < 18 and not Access.wizardp(character)

  @doc "`vote/deprived` 是否仍在 24 小时剥夺期内。"
  def deprived?(character) do
    case get_env(character, :vote_deprived) do
      ts when is_integer(ts) and ts > 0 ->
        System.system_time(:second) - ts < @deprived_seconds

      _ ->
        false
    end
  end

  @doc """
  `vote.c:23-30`：满 24 小时则惰性删除 `vote/deprived` 并放行；否则拒绝。

  返回 `{:ok, character}`（character 可能已清掉过期时间戳）或 `{:error, :deprived}`。
  """
  def check_deprived(character) do
    case get_env(character, :vote_deprived) do
      ts when is_integer(ts) and ts > 0 ->
        if System.system_time(:second) - ts >= @deprived_seconds do
          {:ok, delete_env(character, :vote_deprived)}
        else
          {:error, :deprived}
        end

      _ ->
        {:ok, character}
    end
  end

  @doc "当前 `vote/abuse` 累计值。"
  def abuse_count(character) do
    case get_env(character, :vote_abuse) do
      n when is_integer(n) -> n
      _ -> 0
    end
  end

  @doc """
  滥用 +1（LPC `me->add("vote/abuse", 1)`）。

  返回 `{character, :abuse | :deprived}`；`vote.c:59` 的 `> 50` 表示第 51 次
  才触发剥夺，同时 `delete("vote/abuse")` 并写入当前时间戳。
  """
  def add_abuse(character) do
    count = abuse_count(character) + 1

    if count > @abuse_limit do
      character
      |> put_env(:vote_deprived, System.system_time(:second))
      |> delete_env(:vote_abuse)
      |> then(&{&1, :deprived})
    else
      {put_env(character, :vote_abuse, count), :abuse}
    end
  end

  # ---- 频道封锁（LPC chblk_on / chblk_by） ----

  @doc "LPC `query(\"chblk_on\")`。"
  def channel_blocked?(character), do: truthy?(get_env(character, :chblk_on))

  @doc "LPC `query(\"chblk_by\")`。"
  def channel_blocked_by(character) do
    case get_env(character, :chblk_by) do
      name when is_binary(name) and name != "" -> name
      _ -> nil
    end
  end

  @doc """
  LPC `clone/user/user.c::query_info()`：

      if (query("chblk_on"))
          msg = stringp(query("chblk_by")) ?
              "频道已经被 " + query("chblk_by") + " 关闭。\\n" : "频道被关闭中。\\n";
  """
  def channel_status(character) do
    if channel_blocked?(character) do
      case channel_blocked_by(character) do
        nil -> "频道被关闭中。\n"
        name -> "频道已经被 #{name} 关闭。\n"
      end
    end
  end

  @doc "LPC `set(\"chblk_on\", 1)` + 可选 `set(\"chblk_by\", euid)`。"
  def block_channel(character, by_name \\ nil) do
    character = put_env(character, :chblk_on, 1)

    case by_name do
      name when is_binary(name) and name != "" -> put_env(character, :chblk_by, name)
      _ -> character
    end
  end

  @doc """
  LPC `delete("chblk_on")`。

  `by?` 控制是否连 `chblk_by` 一起删：巫师 `unchblk` 会删（`cmds/wiz/unchblk.c`），
  投票 `vote/unchblk.c:94-99` **只删 `chblk_on`**，故必须分别调用。
  """
  def unblock_channel(character, by? \\ false) do
    character = delete_env(character, :chblk_on)
    if by?, do: delete_env(character, :chblk_by), else: character
  end

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(0), do: false
  defp truthy?(_), do: true
end
