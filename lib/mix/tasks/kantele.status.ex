defmodule Mix.Tasks.Kantele.Status do
  @moduledoc """
  LPC `cmds/wiz/status.c` 与 `cmds/adm/dump.c` 的 Mix 等价入口。

      mix kantele.status [object|detail]
      mix kantele.status object --output OBJ_DUMP

  `object` 列出复制超过 50 个的模块；`detail` 列出前 20 个进程模块分布。
  `--output` 写仓库文件，对应 LPC `dumpallobj()` 写出 `OBJ_DUMP`。
  BEAM 没有 LPC `objects()` 集合，统计口径是进程及其 `:initial_call` 模块，
  与 W1 `status1` 命令使用同一实现。
  """

  use Mix.Task

  @shortdoc "Dump BEAM status as LPC status/dump equivalent"

  alias Kantele.Character.WizardDiagnostics

  @impl Mix.Task
  def run(args) do
    Mix.Task.run("app.start")

    {opts, positional, _invalid} =
      OptionParser.parse(args, switches: [output: :string, help: :boolean])

    text = WizardDiagnostics.status_text(List.first(positional))

    case Keyword.get(opts, :output) do
      nil ->
        Mix.shell().info(String.trim_trailing(text, "\n"))

      path ->
        File.write!(path, text)
        Mix.shell().info("dump all obj to #{path}...ok")
    end
  end
end
