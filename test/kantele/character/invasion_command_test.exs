defmodule Kantele.Character.InvasionCommandTest do
  use ExUnit.Case, async: true

  import Kalevala.ConnTest

  alias Kantele.Character.InvasionCommand
  alias Kantele.Character.PlayerMeta
  alias Kantele.Character.Vitals

  defp character do
    %Kalevala.Character{
      id: "player:invasion-command",
      name: "张三",
      pid: self(),
      room_id: "test:room",
      meta: %PlayerMeta{vitals: %Vitals{qi: 100, max_qi: 100, jing: 100, max_jing: 100}}
    }
  end

  defp output_text(conn) do
    conn.output
    |> Enum.flat_map(fn
      %Kalevala.Character.Conn.Text{data: data} -> [IO.iodata_to_binary(data)]
      _ -> []
    end)
    |> Enum.join("")
  end

  defp record(entries, born_time \\ 1_000) do
    %{
      exists: true,
      wave_number: 1,
      wave_active: true,
      born_time: born_time,
      total_killed: 0,
      all_killed: false,
      entries: entries
    }
  end

  defp yellow_title(rank), do: "{color foreground=\"yellow\"}异族联军{/color}#{rank}"

  test "无 record 时只输出 LPC 的「现在没有入侵的外敌。」" do
    assert InvasionCommand.format(%{exists: false}, 1_000) == "现在没有入侵的外敌。\n"
  end

  test "命令已注册为 invasion" do
    assert {:ok, parsed} = Kantele.Character.Commands.parse("invasion")
    assert parsed.module == InvasionCommand
  end

  test "run 支持注入 record（不依赖守护进程）并输出文本 + prompt" do
    conn = build_conn(character())
    conn = %{conn | private: Map.put(conn.private, :invasion_record, %{exists: false})}

    result = InvasionCommand.run(conn, %{})

    assert output_text(result) == "现在没有入侵的外敌。\n"
    assert Enum.any?(result.output, &match?(%Kalevala.Character.Conn.EventText{}, &1))
  end

  test "表头、24 行五列格式、颜色与倒计时对齐 cmds/std/invasion.c" do
    entries = [
      %{
        number: 1,
        title: yellow_title("小喽啰"),
        name: "Tom",
        exist: true,
        killer: nil
      },
      %{
        number: 10,
        title: yellow_title("最高统帅"),
        name: "倭寇雇佣军-10",
        exist: false,
        killer: "李四(player:li)"
      }
    ]

    text = InvasionCommand.format(record(entries), 1_100)

    assert text =~ "{color foreground=\"white\"}目前抗击异族联军入侵战况：\n{/color}"
    assert text =~ "编号      等级         姓名                状态     杀敌英雄\n"

    # i<9 编号前置空格；未死绿、已死红；杀敌英雄绿。
    tom_padding = String.duplicate(" ", 23 - 3 + 1)
    cjk_padding = String.duplicate(" ", 23 - 13 + 1)

    assert text =~
             " {color foreground=\"red\"}1{/color}  #{yellow_title("小喽啰")}  Tom#{tom_padding}{color foreground=\"green\"}未死{/color}   \n"

    assert text =~
             "{color foreground=\"red\"}10{/color}  #{yellow_title("最高统帅")}  倭寇雇佣军-10#{cjk_padding}{color foreground=\"red\"}已死{/color}   {color foreground=\"green\"}李四(player:li){/color}\n"

    # (3600 - 1100 + 1000) / 60 = 58
    assert text =~ "目前距离下一次外敌入侵还有58分钟。\n"
  end

  test "倒计时不得为负，出生时间缺失按 0 分钟" do
    assert InvasionCommand.format(%{exists: true, born_time: 0, entries: []}, 5_000) =~
             "目前距离下一次外敌入侵还有0分钟。\n"

    assert InvasionCommand.format(%{exists: true, born_time: nil, entries: []}, 5_000) =~
             "目前距离下一次外敌入侵还有0分钟。\n"
  end
end
