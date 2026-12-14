defmodule Kantele.Admin.VfsTest do
  @moduledoc """
  Task #8 W4：LPC VFS 命令的 Mix 等价层定向测试。
  """

  use ExUnit.Case, async: false

  alias Kantele.Admin.Vfs

  setup do
    suffix = System.unique_integer([:positive])
    root = Path.join(System.tmp_dir!(), "kantele_vfs_root_#{suffix}")
    state_dir = Path.join(System.tmp_dir!(), "kantele_vfs_state_#{suffix}")
    File.mkdir_p!(root)
    File.mkdir_p!(state_dir)
    File.mkdir_p!(Path.join(root, "data/wizards/tester"))

    on_exit(fn ->
      File.rm_rf(root)
      File.rm_rf(state_dir)
    end)

    {:ok,
     root: root, state_dir: state_dir, opts: [root: root, state_dir: state_dir, user: "tester"]}
  end

  describe "resolve_path" do
    test "nil/./相对/绝对路径与 .. 折叠", %{opts: opts} do
      assert Vfs.resolve_path("/adm/", nil, opts) == "/adm/"
      assert Vfs.resolve_path("/adm/", ".", opts) == "/adm/"
      assert Vfs.resolve_path("/adm/", "etc/ban.c", opts) == "/adm/etc/ban.c"
      assert Vfs.resolve_path("/adm/etc", "../cmds/ban.c", opts) == "/adm/cmds/ban.c"
      assert Vfs.resolve_path("/adm/", "/d/city/", opts) == "/d/city"
      assert Vfs.resolve_path("/", "a/../../b", opts) == "/b"
    end

    test "~ 系列按 LPC user_path 解析", %{opts: opts} do
      assert Vfs.resolve_path("/adm/", "~", opts) == "/u/tester/"
      assert Vfs.resolve_path("/adm/", "~/", opts) == "/u/tester/"
      assert Vfs.resolve_path("/adm/", "~/work/a.c", opts) == "/u/tester/work/a.c"
      assert Vfs.resolve_path("/adm/", "~lisi", opts) == "/u/lisi/"
      assert Vfs.user_path("wangwu", opts) == "/u/wangwu/"
    end

    test "here 由调用方注入当前房间文件", %{opts: opts} do
      opts = Keyword.put(opts, :here_file, "/d/city/room.c")
      assert Vfs.resolve_path("/adm/", "here", opts) == "/d/city/room.c"
    end
  end

  describe "路径沙箱" do
    test "LPC 根映射到 opts[:root]", %{root: root, opts: opts} do
      expanded_root = Path.expand(root)
      assert {:ok, ^expanded_root} = Vfs.disk_path("/", opts)
      assert {:ok, path} = Vfs.disk_path("/data/test.txt", opts)
      assert path == Path.expand(Path.join(root, "data/test.txt"))
    end

    test "越出 root 的路径被拒绝", %{opts: opts} do
      assert {:error, :outside_root} = Vfs.disk_path("/../outside", opts)
      assert {:error, :outside_root} = Vfs.disk_path("relative", opts)
    end

    test "指向仓库外的符号链接被拒绝", %{root: root, opts: opts} do
      outside =
        Path.join(System.tmp_dir!(), "kantele_vfs_outside_#{System.unique_integer([:positive])}")

      File.write!(outside, "secret")
      on_exit(fn -> File.rm(outside) end)

      case :file.make_symlink(
             String.to_charlist(outside),
             String.to_charlist(Path.join(root, "escape"))
           ) do
        :ok ->
          assert {:error, :outside_root} = Vfs.disk_path("/escape", opts)

        {:error, _} ->
          :ok
      end
    end
  end

  describe "cwd / cwf 状态" do
    test "无状态时使用自己的 /u/<user>/，写入后持久", %{opts: opts} do
      assert Vfs.cwd(opts) == "/u/tester/"
      assert :ok = Vfs.put_cwd("/d/city/", opts)
      assert Vfs.cwd(opts) == "/d/city/"
      assert Vfs.cwf(opts) == ""
      assert :ok = Vfs.put_cwf("/d/city/room.c", opts)
      assert Vfs.cwf(opts) == "/d/city/room.c"
    end

    test "编辑器占用标记可开关", %{opts: opts} do
      refute Vfs.editing?(opts)
      Vfs.put_editing(true, opts)
      assert Vfs.editing?(opts)
      Vfs.finish_edit(opts)
      refute Vfs.editing?(opts)
    end
  end

  describe "cat / more" do
    test "cat 读取普通文件，缺文件与目录返回 LPC 文案", %{root: root, opts: opts} do
      File.write!(Path.join(root, "hello.txt"), "你好\nworld\n")
      assert {:ok, "你好\nworld\n"} = Vfs.cat("/hello.txt", opts)
      assert {:error, "没有这个档案。\n"} = Vfs.cat("/missing.txt", opts)
      assert {:error, "没有这个档案。\n"} = Vfs.cat("/data", opts)
    end

    test "cat 超过 32000 字节提示用 more", %{root: root, opts: opts} do
      File.write!(Path.join(root, "large.txt"), String.duplicate("x", 32_001))
      assert {:error, "文件太长，请用 more 指令查看。\n"} = Vfs.cat("/large.txt", opts)
    end

    test "more 保留 30 行分页、行号和阅读完毕", %{root: root, opts: opts} do
      lines = for n <- 1..35, do: "line-#{n}"
      File.write!(Path.join(root, "lines.txt"), Enum.join(lines, "\n"))

      {:ok, first} = Vfs.more_file("/lines.txt", 1, 30, opts)
      assert first =~ "-------- 文件的顶部 --------"
      assert first =~ "       1line-1"
      assert first =~ "      30line-30"
      assert first =~ "- 未完("

      {:ok, last} = Vfs.more_file("/lines.txt", 31, 30, opts)
      assert last =~ "从第 31 行开始 5 行"
      assert last =~ "阅读完毕。"

      assert {:error, "连续显示的行数必须小于等于300。\n"} = Vfs.more(lines, 1, 301)
    end
  end

  describe "cd / mkdir / pwd" do
    test "cd 无参回用户目录，目录不存在时拒绝", %{root: root, opts: opts} do
      File.mkdir_p!(Path.join(root, "data/wizards/tester/work"))
      assert {:ok, text, _disk} = Vfs.cd(nil, opts)
      assert text == "当前目录变更为：/u/tester/\n"
      assert {:ok, text, _disk} = Vfs.cd("work", opts)
      assert text == "当前目录变更为：/u/tester/work/\n"
      assert {:error, "没有这个目录。\n"} = Vfs.cd("nope", opts)
    end

    test "mkdir 单层成功，重复创建保留失败文案", %{opts: opts} do
      assert {:ok, "Ok.\n"} = Vfs.mkdir("/newdir", opts)
      assert {:error, "你没有在这里建子目录的权利。\n"} = Vfs.mkdir("/newdir", opts)
    end

    test "pwd 同时显示 cwd 与 cwf", %{opts: opts} do
      Vfs.put_cwd("/d/city/", opts)
      Vfs.put_cwf("/d/city/room.c", opts)
      assert Vfs.pwd_text(opts) == "Cwd: /d/city/\nCwf: /d/city/room.c\n"
    end
  end

  describe "ls" do
    test "目录在前、普通列显示 <dir> 与 k", %{root: root, opts: opts} do
      File.mkdir_p!(Path.join(root, "list/subdir"))
      File.write!(Path.join(root, "list/z.txt"), String.duplicate("a", 2048))
      File.write!(Path.join(root, "list/a.txt"), "ok")

      assert {:ok, "/list/", entries, false} = Vfs.ls(["/list"], opts)
      assert Enum.map(entries, & &1.raw_name) == ["subdir", "a.txt", "z.txt"]

      {:ok, "/list/", entries, false} = Vfs.ls(["/list"], opts)
      text = Vfs.ls_text("/list/", entries, false, opts)
      assert text =~ "<dir>"
      assert text =~ "2k"
      assert text =~ "subdir/"
    end

    test "-l 显示 NAME/SIZE/LOADING/MODIFIED TIME", %{root: root, opts: opts} do
      File.write!(Path.join(root, "detail.c"), "x")
      assert {:ok, "/", entries, true} = Vfs.ls(["-l", "/"], opts)
      text = Vfs.ls_text("/", entries, true, opts)
      assert text =~ "NAME"
      assert text =~ "SIZE"
      assert text =~ "LOADING"
      assert text =~ "MODIFIED TIME"
    end

    test "空目录与缺目录分别返回 LPC 文案", %{root: root, opts: opts} do
      File.mkdir_p!(Path.join(root, "empty"))
      assert {:error, text} = Vfs.ls(["/empty"], opts)
      assert text =~ "目录(/empty/)是空的。"
      assert {:error, text} = Vfs.ls(["/missing"], opts)
      assert text =~ "没有这个目录(/missing)。"
    end
  end

  describe "cp / mv / rm" do
    test "cp 复制文件，目标是目录时保留文件名", %{root: root, opts: opts} do
      File.mkdir_p!(Path.join(root, "src"))
      File.mkdir_p!(Path.join(root, "dst"))
      File.write!(Path.join(root, "src/a.txt"), "a")
      assert {:ok, "Ok.\n"} = Vfs.cp("/src/a.txt", "/dst", opts)
      assert File.read!(Path.join(root, "dst/a.txt")) == "a"
      assert {:error, text} = Vfs.cp("/missing", "/dst", opts)
      assert text =~ "无法复制"
    end

    test "cp -R 必须管理员，禁止复制到自身子路径，递归保留嵌套文件", %{root: root, opts: opts} do
      File.mkdir_p!(Path.join(root, "tree/sub"))
      File.write!(Path.join(root, "tree/a.txt"), "a")
      File.write!(Path.join(root, "tree/sub/b.txt"), "b")

      assert {:error, "只有管理员才能使用 -R 参数。\n"} =
               Vfs.cp("/tree", "/copy", Keyword.put(opts, :recursive?, true))

      admin_opts = opts |> Keyword.put(:recursive?, true) |> Keyword.put(:admin?, true)
      assert {:error, text} = Vfs.cp("/tree", "/tree/sub/copy", admin_opts)
      assert text =~ "不能将一个路径复制到自身或者是子路径中"

      assert {:ok, text} = Vfs.cp("/tree", "/copy", admin_opts)
      assert text =~ "个文件被成功复制"
      assert File.read!(Path.join(root, "copy/a.txt")) == "a"
      assert File.read!(Path.join(root, "copy/sub/b.txt")) == "b"
    end

    test "mv 成功返回 Ok，源文件不存在返回 LPC 文案", %{root: root, opts: opts} do
      File.write!(Path.join(root, "old.txt"), "x")
      assert {:ok, "Ok.\n"} = Vfs.mv("/old.txt", "/new.txt", opts)
      assert File.read!(Path.join(root, "new.txt")) == "x"
      assert {:error, "源文件名字错误。\n"} = Vfs.mv("/none", "/x", opts)
    end

    test "rm 删除文件与空目录，非空目录需 -R", %{root: root, opts: opts} do
      File.write!(Path.join(root, "f.txt"), "x")
      File.mkdir_p!(Path.join(root, "empty_dir"))
      File.mkdir_p!(Path.join(root, "full/sub"))
      File.write!(Path.join(root, "full/sub/x.txt"), "x")

      assert {:ok, text} = Vfs.rm("/f.txt", opts)
      assert text =~ "总共有1个文件被成功删除"
      assert {:ok, _text} = Vfs.rm("/empty_dir", opts)
      assert {:error, text} = Vfs.rm("/full", opts)
      assert text =~ "试图删除一个非空的目录"
    end

    test "rm -R 需管理员、拒绝通配符与根目录，递归后计数", %{root: root, opts: opts} do
      File.mkdir_p!(Path.join(root, "r_tree/sub"))
      File.write!(Path.join(root, "r_tree/a.txt"), "a")
      File.write!(Path.join(root, "r_tree/sub/b.txt"), "b")

      assert {:error, "只有管理员才能使用 -R 参数。\n"} =
               Vfs.rm("/r_tree", Keyword.put(opts, :recursive?, true))

      admin_opts = opts |> Keyword.put(:recursive?, true) |> Keyword.put(:admin?, true)
      assert {:error, text} = Vfs.rm("/*", admin_opts)
      assert text =~ "不能使用通配符"
      assert {:error, "你不能删除根目录。\n"} = Vfs.rm("/", admin_opts)

      assert {:ok, text} = Vfs.rm("/r_tree", admin_opts)
      assert text =~ "总共有2个文件被成功删除"
      refute File.exists?(Path.join(root, "r_tree"))
    end
  end

  describe "Mix task" do
    test "kantele.vfs 路由 mkdir/pwd，rm -R 必须显式 --force", %{root: root, state_dir: state_dir} do
      args = ["--root", root, "--state-dir", state_dir, "--user", "tester"]

      Mix.Tasks.Kantele.Vfs.run(["mkdir", "/cli_dir" | args])
      assert File.dir?(Path.join(root, "cli_dir"))

      Mix.Tasks.Kantele.Vfs.run(["pwd" | args])

      Mix.Tasks.Kantele.Vfs.run(["rm", "-R", "/cli_dir" | args])
      assert File.dir?(Path.join(root, "cli_dir"))

      Mix.Tasks.Kantele.Vfs.run(["rm", "-R", "/cli_dir", "--admin", "--force" | args])
      refute File.dir?(Path.join(root, "cli_dir"))
    end
  end

  describe "edit" do
    test "权限门、占用锁、cwf 与审计日志", %{root: root, opts: opts} do
      File.write!(Path.join(root, "a.txt"), "x")

      assert {:error, "你不能编辑这个文件。\n"} = Vfs.edit("/a.txt", opts)

      enabled = Keyword.put(opts, :edit_enabled?, true)
      assert {:ok, disk} = Vfs.edit("/a.txt", enabled)
      assert disk == Path.expand(Path.join(root, "a.txt"))
      assert Vfs.cwf(enabled) == "/a.txt"
      assert Vfs.editing?(enabled)
      assert {:error, "你已经在使用编辑器了。\n"} = Vfs.edit("/a.txt", enabled)

      log = Vfs.audit_log(enabled)
      assert File.read!(log) =~ "tester edit /a.txt"

      Vfs.finish_edit(enabled)
      refute Vfs.editing?(enabled)
    end

    test "无参返回 LPC 格式提示", %{opts: opts} do
      assert {:error, "指令格式：edit <档名>\n"} = Vfs.edit(nil, Keyword.put(opts, :edit_enabled?, true))
    end
  end
end
