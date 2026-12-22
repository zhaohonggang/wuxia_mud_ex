defmodule Kantele.Communication.BroadcastChannel do
  use Kalevala.Communication.Channel
end

defmodule Kantele.Communication.WaidiChannel do
  use Kalevala.Communication.Channel
end

defmodule Kantele.Communication do
  @moduledoc false

  use Kalevala.Communication

  require Logger

  @impl true
  def initial_channels() do
    # LPC channeld.c 的 15 频道（sys/wiz/debug/inter/chat/ic/bill/ultra/shout/
    # rumor/sing/party/family/rultra/waidi）+ EX 兼容 general。
    # 注册表单一事实源是 Kantele.Character.Channels；这里只给框架建
    # 频道 GenServer（订阅者广播在频道进程，族群/tune 过滤在玩家进程
    # ChannelEvent echo 侧，见其 moduledoc）。
    verbs =
      Kantele.Character.Channels.all()
      |> Enum.reject(&(&1 == "league"))

    Enum.map(verbs, fn verb ->
      {verb, Kantele.Communication.BroadcastChannel, []}
    end)
  end

  @doc """
  系统公告使用的虚拟角色

  频道消息的 character 字段在玩家侧渲染（telnet 视图与 Web 端 reducer 都会读
  id/name），无 conn 的系统公告挂上它即可复用整条渲染链路。
  """
  def system_character() do
    %{id: "", name: "系统", description: ""}
  end

  @doc """
  以系统身份向频道发布公告（供 Kickoff 等无 conn 的进程使用）

  发布链路上的任何异常/退出都吞掉只记日志，返回 :ok 或 {:error, reason}，
  保证调用方不受影响。
  """
  def announce(channel_name, text) do
    try do
      event = %Kalevala.Event{
        acting_character: nil,
        from_pid: self(),
        topic: Kalevala.Event.Message,
        data: %Kalevala.Event.Message{
          channel_name: channel_name,
          character: system_character(),
          id: Kalevala.Event.Message.generate_id(),
          text: text,
          type: "announcement"
        }
      }

      publish(channel_name, event, [])
    rescue
      e ->
        Logger.warn("Failed to announce on #{channel_name} - #{Exception.message(e)}")

        {:error, :announce_failed}
    catch
      :exit, reason ->
        Logger.warn("Failed to announce on #{channel_name} - #{inspect(reason)}")

        {:error, :announce_failed}
    end
  end

  @doc """
  向频道注册回调模块，支持自定义超时（供 SpawnController 等角色启动路径使用）

  超时放宽到 30 秒：世界加载期（Kickoff.apply_world/3）顺序启动所有角色，
  每个角色都要 Cache.register 一次 characters:<id> 频道，每次都会启动
  Channel 子进程。角色数量多时累积延迟会超过 GenServer.call 默认 5000ms，
  导致 NPC/玩家角色启动失败。与 P7 PunishDaemon 的 sys 公告无关，是预先
  存在的启动竞态问题。
  """
  def register_with_timeout(channel_name, callback_module, options, timeout) do
    cache_name = config([])[:cache_name]
    GenServer.call(cache_name, {:register, {channel_name, callback_module, options}}, timeout)
  end
end
