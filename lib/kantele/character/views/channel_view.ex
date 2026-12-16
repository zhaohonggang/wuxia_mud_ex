defmodule Kantele.Character.ChannelView do
  @moduledoc """
  频道渲染：对应 LPC `channeld.c` 的 `msg_speak`/`msg_emote` 模板拼接
  （`sprintf(channels[verb]["msg_speak"], who, arg)` 等）。

  LPC 原版把整行拼好（带 ansi 色码）后 `message()` 发送；EX 的架构是
  「命令发结构化 meta，View 按收听者拼行」，所以发言者身份行（who）、
  动态前缀（帮派名/门派名/同盟名 `prefix`）由 `ChannelCommand` 组装后
  放进 `event.data.meta`：
  - `who`：发言者显示名（含 rumor 的「某人」）；named 时 who 的
    `[Id]` 判定（LPC `who == me->name(1)` 时加 msg_color + "[Id]"）在
    这里按 character.id 拼装——仅当 who 不等于带后缀名时才加（见下方说明）
  - `who_kind`："named" | "anonymous" | "shout"
  - `prefix`：动态频道前缀（party/family/league 的组名拼装；nil 用表内模板）
  - `listen_verb`：原始频道 verb（ultra 发布到 chat 频道但模板仍是 ultra 的）
  - `emote`：是否频道表情（true 时用 msg_emote 模板）
  - shout 专用：meta.who = 发言者名，meta.self_text = 自 echo 行

  色码映射（LPC ansi.h → EX 的 `{color}` 标记语法，`~i` sigil）：
  HIR→red、HIY→yellow、HIW→white、HIG→green、HIC→cyan、HIM→magenta、
  WHT→white（LPC 表里 rultra 是 WHT 非高亮白；EX 标记里 white 同形，
  保留 white 并在 msg_color 里区分为登记值，不另建标记）。

  LPC 里 who[0] == 27（ESC）时前缀补 NOR：「名字已带 title 色码」的情况。
  EX 的 who 是纯文本（CharacterView.name 拼出的纯文本行不含 ansi），
  该分支在 EX 等价为 no-op——who 天然以名字开头，不可能以 ESC 开头。

  generic/waidi 兼容行：meta 为空时回退到 EX 旧的 listen/echo 格式
  （`[general] You say,` 等英文骨架），保持 general 既有行为字节不变；
  waidi 的 `WaidiCommand` 发布行同样回退旧格式（其 on/off 子命令模型
  不在本次 LPC 管道内，见 WaidiCommand moduledoc）。
  """

  use Kalevala.Character.View

  alias Kalevala.Character.Conn.EventText
  alias Kantele.Character.CharacterView
  alias Kantele.Character.Channels

  def render("name", %{name: name}) do
    ~i({color foreground="white"}[#{name}]{/color})
  end

  # shout 自 echo（LPC: write(HIW + "你纵声长啸：" + arg + "\n" + NOR)）
  def render("echo", %{channel_name: "shout", meta: meta}) when is_map(meta) do
    text = Map.get(meta, :self_text) || ""

    %EventText{
      topic: "Channel.Broadcast",
      data: %{channel_name: "shout", character: nil, id: nil, text: text},
      text: [colorize("white", text)]
    }
  end

  def render("echo", %{
        channel_name: channel_name,
        character: character,
        id: id,
        text: text,
        meta: meta
      })
      when is_map(meta) do
    spec = Channels.get(meta[:listen_verb] || channel_name)

    %EventText{
      topic: "Channel.Broadcast",
      data: %{
        channel_name: channel_name,
        character: character,
        id: id,
        text: text
      },
      text: [render_line(spec, meta, text)]
    }
  end

  # 兼容：meta 缺失（general/waidi 旧路径、announce 的 speech 形态等）
  def render("echo", %{channel_name: channel_name, character: character, id: id, text: text}) do
    %EventText{
      topic: "Channel.Broadcast",
      data: %{
        channel_name: channel_name,
        character: character,
        id: id,
        text: text
      },
      text: [
        render("name", %{name: channel_name}),
        ~i( You say, ),
        ~i("{color foreground="green"}#{text}{/color}"\n)
      ]
    }
  end

  def render("listen", %{
        channel_name: channel_name,
        character: character,
        id: id,
        text: text,
        meta: meta
      })
      when is_map(meta) do
    spec = Channels.get(meta[:listen_verb] || channel_name)

    %EventText{
      topic: "Channel.Broadcast",
      data: %{
        channel_name: channel_name,
        character: character,
        id: id,
        text: text
      },
      text: [render_line(spec, meta, text)]
    }
  end

  def render("listen", %{
        channel_name: channel_name,
        character: character,
        id: id,
        text: text
      }) do
    %EventText{
      topic: "Channel.Broadcast",
      data: %{
        channel_name: channel_name,
        character: character,
        id: id,
        text: text
      },
      text: [
        render("name", %{name: channel_name}),
        ~i( #{CharacterView.render("name", %{character: character})} says, ),
        ~i("{color foreground="green"}#{text}{/color}"\n)
      ]
    }
  end

  # shout 他人行（LPC: msg = HIW + me->name(1) + "纵声长啸：" + arg + "\n" + NOR）
  def render("shout", %{channel_name: "shout", text: text, meta: meta}) when is_map(meta) do
    who = Map.get(meta, :who) || ""

    %EventText{
      topic: "Channel.Broadcast",
      data: %{channel_name: "shout", character: nil, id: nil, text: text},
      text: [colorize("white", "#{who}纵声长啸：#{text}\n")]
    }
  end

  # 系统公告（如世界加载失败广播）：data 里仍带一个虚拟角色，
  # 保证 Web 端 channelReducer 读 character.id/name 不出错
  def render("system", %{channel_name: channel_name, text: text}) do
    character = Kantele.Communication.system_character()

    %EventText{
      topic: "Channel.Broadcast",
      data: %{
        channel_name: channel_name,
        character: character,
        id: nil,
        text: text
      },
      text: [
        render("name", %{name: channel_name}),
        ~i( {color foreground="yellow"}#{character.name}:{/color} {color foreground="yellow"}#{text}{/color}\n)
      ]
    }
  end

  # ---- LPC 模板渲染 ----

  # spec 为 nil（未注册频道，理论不可达）时回退到带 channel_name 的旧骨架行
  defp render_line(nil, meta, text) do
    who = Map.get(meta, :who) || ""
    body = if meta[:emote], do: "#{who}#{text}", else: "#{who}：#{text}\n"
    body
  end

  defp render_line(spec, meta, text) do
    channel = spec
    prefix = Map.get(meta, :prefix) || template_prefix(channel, meta[:emote])
    who = speaker_line(meta, channel)

    body =
      if meta[:emote] do
        # LPC emote：msg = sprintf(msg_emote, localmsg)，localmsg 已是拼好的
        # 表情整句（如「张三哈哈大笑」；rumor 的在命令层已匿名化）
        "#{prefix}#{text}"
      else
        speak_body(channel, who, text)
      end

    colorize(channel.msg_color, body)
  end

  # 普通 speak 模板「<prefix>%s：%s\n」；sing 特例「<prefix>%s唱道：%s......\n」
  # （LPC 表里只有 sing 模板在两个 %s 之间有字）。
  defp speak_body(channel, who, text) do
    template = channel.msg_speak

    cond do
      is_nil(template) ->
        "#{who}：#{text}\n"

      channel.verb == "sing" ->
        "#{who}唱道：#{text}......\n"

      true ->
        "#{who}：#{text}\n"
    end
  end

  # 模板前缀（【东拉西扯】等）：从 msg_speak/msg_emote 里取第一个 %s 之前的部分。
  # sing 的 msg_speak 是「【心府乐笙】%s唱道：%s......\n」，前缀仍是「【心府乐笙】」，
  # who 之后的「唱道：」与尾缀「......」由 speak_body 拼装。
  defp template_prefix(channel, emote?) do
    template = if emote?, do: channel.msg_emote, else: channel.msg_speak

    case template do
      nil -> ""
      t -> t |> String.split("%s", parts: 2) |> List.first()
    end
  end

  defp speaker_line(meta, channel) do
    who = Map.get(meta, :who) || ""

    case Map.get(meta, :who_kind) do
      "anonymous" ->
        who

      _ ->
        if channel.name_raw do
          who
        else
          suffix_id(meta[:character_id], who)
        end
    end
  end

  # LPC: who == me->name(1) 时追加 "[Id]"（大写首字母）。name(1) 是带
  # title/nickname 的完整名；EX 的 who 由命令层给裸名，不含 title，
  # 天然 == name(1) 的裸名分支，故总是加后缀——但若 who 已含「（ID）」
  # 形态（CharacterView.name 的输出），加后缀会重复。
  defp suffix_id(nil, who), do: who

  defp suffix_id(id, who) do
    trimmed = String.trim(to_string(id))

    if trimmed == "" or String.contains?(who, "(" <> trimmed <> ")") do
      who
    else
      who <> "[" <> capitalize_id(trimmed) <> "]"
    end
  end

  defp capitalize_id(id) do
    case String.split_at(id, 1) do
      {"", _} -> id
      {first, rest} -> String.upcase(first) <> rest
    end
  end

  defp colorize(color, text) do
    ~i({color foreground="#{color}"}#{text}{/color})
  end
end
