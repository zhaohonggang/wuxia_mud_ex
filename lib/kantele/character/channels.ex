defmodule Kantele.Character.Channels do
  @moduledoc """
  频道注册表：LPC `adm/daemons/channeld.c` 的 `channels` 映射（15 频道）单一事实源。

  命令层（`ChannelCommand`，对应 `do_channel/4`）取守卫字段，视图层
  （`ChannelView`）取 `msg_speak`/`msg_emote` 模板，投递过滤
  （`ChannelEvent.filter_listener?/2`，对应 `filter_listener/3`）取 `only` 族群。

  - `verb`：玩家输入的动词（也是 `message("channel:" <> verb)` 的子类；LPC 里
    `ultra` 的消息子类是 `channel:chat`，见 `ChannelCommand` 的 speak 管道）。
  - `name`：频道中文名（tune 自动打开提示、年龄门拒绝语用）。`shout` 无 `name`
    （LPC 表里只有 `msg_speak`），`tune` 提示不走它。
  - `name_raw`：发言者显示名是否带 id 后缀（LPC `name(channels[verb]["name_raw"])`）。
  - `only`：族群门（"wiz"/"party"/"family"/"league"）；nil 表示无族群过滤。
  - `anonymous`：匿名发言者显示名（rumor 的 "某人"）。
  - `for_listen`：只能收听不能发言（rultra，channeld.c:433）。
  - `msg_speak` / `msg_emote`：LPC 模板（`%s` 占位），渲染时由 View 去 ansi 后拼装。
    `bill` 无 `msg_emote`（LPC 表里没有）——`bill*` 表情走「频道不支持表情动词」拒绝；
    `shout` 的 speak 是专用拼装（见 ChannelCommand shout 分支），模板仅作登记备查。
  - `extra`：EX 兼容频道（general/waidi 是 EX 既有路径，保留不删；不在 LPC 表内）。

  LPC 不在此建模（无 EX 对应基础设施，登记为后续项）：
  intermd（GCHANNEL 跨服中继）、QQ 同步、SPECIAL_NPC/ROBOT_NPC 上报、
  channel 日志文件（omit_log）、`arch` 族群门（表里无 channel 定义该门，只有
  filter_listener 处理分支）。
  """

  defmodule Channel do
    @moduledoc false
    defstruct [
      :verb,
      :name,
      :msg_color,
      :msg_speak,
      :msg_emote,
      only: nil,
      anonymous: nil,
      name_raw: false,
      for_listen: false,
      extra: false
    ]
  end

  # 注册表在函数体内构建：嵌套 Channel struct 的字面量不能放在模块属性里
  # （Elixir 1.13 同上下文 struct 编译错误）。条目量小，每次调用重建可接受。
  defp channel_map do
    %{
      "sys" => %Channel{
        verb: "sys",
        name: "系统",
        msg_color: "red",
        msg_speak: "【系统报告】%s：%s\n",
        msg_emote: "【系统报告】%s",
        only: "wiz"
      },
      "wiz" => %Channel{
        verb: "wiz",
        name: "巫师",
        msg_color: "yellow",
        msg_speak: "【巫师频道】%s：%s\n",
        msg_emote: "【巫师频道】%s",
        only: "wiz"
      },
      "debug" => %Channel{
        verb: "debug",
        name: "调试",
        msg_color: "white",
        msg_speak: "【调试信息】%s：%s\n",
        msg_emote: "【调试信息】%s",
        only: "wiz"
      },
      "inter" => %Channel{
        verb: "inter",
        name: "同盟",
        msg_color: "green",
        msg_speak: "【同盟交谈】%s：%s\n",
        msg_emote: "【同盟交谈】%s",
        only: "league",
        name_raw: true
      },
      "chat" => %Channel{
        verb: "chat",
        name: "闲聊",
        msg_color: "cyan",
        msg_speak: "【东拉西扯】%s：%s\n",
        msg_emote: "【东拉西扯】%s"
      },
      "ic" => %Channel{
        verb: "ic",
        name: "异域",
        msg_color: "cyan",
        msg_speak: "【异域传闻】%s：%s\n",
        msg_emote: "【异域传闻】%s"
      },
      "bill" => %Channel{
        verb: "bill",
        name: "交易",
        msg_color: "yellow",
        msg_speak: "【转手交易】%s：%s\n",
        msg_emote: nil,
        name_raw: true
      },
      "ultra" => %Channel{
        verb: "ultra",
        name: "大宗师",
        msg_color: "white",
        msg_speak: "【大 宗 师】%s：%s\n",
        msg_emote: "【大 宗 师】%s"
      },
      "shout" => %Channel{
        verb: "shout",
        name: nil,
        msg_color: "white",
        msg_speak: "%s纵声长啸：%s\n",
        msg_emote: nil
      },
      "rumor" => %Channel{
        verb: "rumor",
        name: "谣言",
        msg_color: "magenta",
        msg_speak: "【谣言四起】%s：%s\n",
        msg_emote: "【谣言四起】%s",
        anonymous: "某人"
      },
      "sing" => %Channel{
        verb: "sing",
        name: "歌唱",
        msg_color: "green",
        msg_speak: "【心府乐笙】%s唱道：%s......\n",
        msg_emote: "【心府乐笙】%s"
      },
      "party" => %Channel{
        verb: "party",
        name: "帮派",
        msg_color: "green",
        msg_speak: "【本帮话语】%s：%s\n",
        msg_emote: "【本帮话语】%s",
        only: "party"
      },
      "family" => %Channel{
        verb: "family",
        name: "同门",
        msg_color: "green",
        msg_speak: "【同门话语】%s：%s\n",
        msg_emote: "【同门话语】%s",
        only: "family"
      },
      # 同盟发言面（LPC 无独立 league 频道；其模板由 do_channel 的 only=="league"
      # 分支按发送者所属同盟名动态拼装——同 inter 共用族群门与 league_name 键）。
      # 玩家动词 `league` 归 LeagueCommand 子命令系统；本条目只供 filter_listener
      # 族群判定与 `inter*` 表情的同盟名拼装，不注册发言动词。
      "league" => %Channel{
        verb: "league",
        name: "同盟",
        msg_color: "green",
        msg_speak: nil,
        msg_emote: nil,
        only: "league"
      },
      "rultra" => %Channel{
        verb: "rultra",
        name: "塞外宗师",
        msg_color: "white",
        msg_speak: "【塞外宗师】%s：%s\n",
        msg_emote: "【塞外宗师】%s",
        for_listen: true
      },
      "waidi" => %Channel{
        verb: "waidi",
        name: "外敌入侵",
        msg_color: "white",
        msg_speak: "【外敌入侵】%s：%s\n",
        msg_emote: "【外敌入侵】%s",
        extra: true
      },
      # EX 既有兼容频道（非 LPC；登录订阅 + 系统公告走它，保留不动）
      "general" => %Channel{
        verb: "general",
        name: "公共",
        msg_color: "white",
        msg_speak: nil,
        msg_emote: nil,
        extra: true
      }
    }
  end

  @doc "全部频道 verb 列表（约 17 个：LPC 15 + league 发言面 + EX 的 general 兼容）"
  def all, do: Map.keys(channel_map())

  @doc "取频道定义；未注册返回 nil"
  def get(verb), do: Map.get(channel_map(), verb)

  @doc "verb 是否已注册（LPC `undefinedp(channels[verb])` 的反向）"
  def registered?(verb), do: Map.has_key?(channel_map(), verb)
end
