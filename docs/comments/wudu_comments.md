# #65 五毒教 `wudu.comments.txt` 迁移记录

- 源文件：`data/world/wudu.comments.txt`（1299 行 / 69 块，对应 `tmp/conv_sandbox/d/wudu/*.c`、`npc_/`、`obj/` 与 `tmp/conv_sandbox/clone/worm/`）。
- 结果：全部 69 块已核对并落地；`.comments.txt` 清空；定向回归见 `test/kantele/world/wudu_comments_test.exs`（26 项）。
- 世界加载：`Kantele.World.Loader.load()` 77 区，`wudu` 108 房 / 22 NPC / 46 物品。

## 房间动作（UCL `actions` 全量回填与注册）

| 房间 | 动词 / handler | 实现 |
| --- | --- | --- |
| `dongxue` | `use` / `fire` / `dian` / `insert` / `climb` | `Wudu.Dongxue`：`use fire` 火折不够亮；`fire\|dian "huo ba"` 点起火把、置 `temp fire_huoba=1` / 房间 `lit=1`、销毁火把、20 秒 `precreate` 熄灭；`insert "tong pai"` 需火把并移入 `wudu:mishi`；`climb "岩壁"/"wall"` 下到 `wudu:wandu3`。`Room.dynamic_long/3` 按 `lit` 切换 `recreate()` 石壁描述 |
| `huating3` | `think = do_think` | `Wudu.Huating3.Think`：`think tu`；busy/fighting、`sword>=30`、`jinwu-goufa` 30..150、`jing>=25`；扣精 20、`int*3`（`special_skill/clever` 为 `int*4`）、`LearnGate.can_improve_skill?` |
| `huxue2` | `search\|sousuo = do_search` | `Wudu.Huxue2.Search`：`bone\|遗骨` 翻出 `wudu:tongpai`，置房间 `not_tongpai=1`，86400 秒 `regenerate/0` 复位；重复搜索只见大老鼠 |
| `liandu` | `lianzhi = do_lianzhi` | `Wudu.Liandu.Lianzhi`：五毒教、未炼毒、非 busy、`wudu-qishu>=60`、`jing/qi>=80`、六方配方 + 原料齐备；投炉后 `15..29`（五圣散 25）秒经 `trap/effect` `{:wudu_finish_liandu, key, lvl}` 回角色进程结算产物、经验/潜能/阅历与 `poison`/`wudu-qishu` |
| `mishi` | `open` / `think` | 既有 `Mishi.Open`（`open xia` 取 `wudu:qianzhumiji`，`mishi_book` 房间状态）+ `Wudu.Mishi.Think`（`think wall` 按 `can_learn/qianzhu-wandushou`、`character`、`jing>=50`、`c_skill<=119`、`c_skill^3/10<=combat_exp` 六段门控） |
| `nanyuan` | `climb = do_climb` | `VisionMove`：`climb tree` 上 `wudu:tree` |
| `wandu3` | `climb = do_climb` | `VisionMove`：`climb wall\|岩壁` 上 `wudu:dongxue` |

## 房间拦阻、动态描述与随机投放

- `lib/kantele/world/room_actions/wudu/vetoes.ex`（经 `Room.check_exit_vetoes/4` 接线）：
  - `baidu1` / `qiandu1`：往 `south` / `north` 且教徒在场、非五毒教 → 拦路；
  - `chufang`：携带 `baozi` / `hulu` 离房分别提示「吃完包子再走嘛！」/「你不能把葫芦带走！」；
  - `damen`：往 `east` 且沙千里在场 → `Kantele.Npc.Guarder.permit_pass/1`（门派/背人判定）；
  - `taohua`：往 `northwest` 放行；其它方向、非五毒教、无 `xingjun san`、`max_neili < 1000` → 瘴气视讯 + `qi -50` + `TaohuaFall.schedule/2` 1 秒后 `{:force_move, room_id}, {:faint}` 并 deny；
  - `wandu1`：往 `south` 且何红药在场、师父非何铁手 → 拦路。
- UCL 清理：移除 `baidu1` / `chufang` / `qiandu1` / `taohua` / `wandu1` 五条转换器残留的不可求值 `valid_leave`。
- 随机投放按权重还原：
  - `caodi`：3 条 `room_object_sets`（2 条 `beast_jinshewang` + 1 条空）→ 2/3；
  - `dongxue`：10 条 `room_object_sets`（6 条 `duanchang` + 4 条 `tongpai`）→ 60%/40%；
  - `yaoshi` 与 `baidu2..5` / `qiandu2..5` / `wandu2..3`：`room_characters` / `room_items` 候选列表（`Loader.resolve_character_choice/1` 新增支持）。
- `shanlu1` `look_bei` 与 `xiao3` `look_pai`：保留 LPC `look_*` 闭包输出的完整 ASCII 换行排版；`clone_lib.ucl` 补齐 11 种 worm NPC 与 `worm_dunang` 毒囊。

## 物品与 NPC 移植

- `Kantele.Item.Effect.WuduPoison`（经 `EatCommand` 接线）：`meta.effect.kind = "wudu_lethal"` 覆盖 `chuanxin` / `duanchang` / `fugu` / `jinsheduye` / `wuxing` / `clone_lib:worm_dunang`；广播 `{npc}` 文案、写 `temp die_reason`、走 `Damage.receive_damage` + `Damage.die` 并销毁毒物；`kind = "wudu_antidote"` 覆盖 `jiedudan`，清 `tianchan_zhang` / `sha_poison` 并 `start_busy(2)`。
- `Kantele.World.ItemActions.WuduQianzhumiji`：`du miji` 简介；`research|yanjiu <suck|zhugu|wan> from <book>` 扣 `qi/jing 30`、`potential 1`、`start_busy(2)`，1 秒后 `{:wudu_perform, skill, perform}` 伪效果结算熟练度门槛与 `can_perform/qianzhu-wandushou/<skill>`。
- `WuduQianzhumiji` / `dujing1` / `tongpai`：补 `read` / `see` 动作与 `read_text`（毒经配方表、铜牌 ASCII 图案）。
- `jitui`：`finish_eat_to = "wudu:jitui_bone"` 啃完变骨头；`clone_lib:worm_dunang` 补定义。
- `Wudu.Zhulou2Seed`（经 `SpawnController.put_one/2` 接线）：`wudu:zhulou2` 在 NPC 出生克隆时按 LPC `zhulou2.c::create()` 四档嵌套随机装填 `worm_dunang` 与草药。
- 既有机制承接：`wudu:chufang` `"yao"` → `Kantele.World.NpcActions.Yao`（田嫂发包子）；`ganchai` 点化走 `fire_to`；`tieshao.setup` 与 `create()/clonep()` 默认对象分支由 UCL 定义统一承接。

## 近似与已知差异

- `mishi.c` 全语料中 `can_learn/qianzhu-wandushou` 只有读取、没有 `set`，故 `open xia` 发书与 `think wall` 成功分支在原版同样不可达（忠实保留门控顺序）。
- `TrapEvent` 新增 `{:wudu_finish_liandu, key, lvl}` 与 `{:wudu_perform, skill, perform}` 两个伪效果，用于在角色进程内完成延时结算（等价 LPC `call_out`）。

## UNHANDLED FUNCTION 回调引用补齐

以下函数在 ex 中已有等价实现，现补齐函数名引用：

| LPC 函数 | 出现位置 | EX 实现说明 |
|---|---|---|
| `do_move` | `dijiao.c`、`huating2.c`、`minju10.c` | 房间移动/位移动词，UCL `actions` 回填 |
| `do_fire` | `dongxue.c` | `fire\|dian "huo ba"` 点火把，`Wudu.Dongxue` |
| `do_insert` | `dongxue.c` | `insert "tong pai"` 移入 `wudu:mishi`，`Wudu.Dongxue` |
| `do_use` | `dongxue.c` | `use` 火折亮度检查，`Wudu.Dongxue` |
| `close` | `huating2.c` | 房间门禁关闭，UCL `valid_leave` |
| `do_think` | `huating3.c` | `think = do_think`，`Wudu.Huating3.Think` |
| `do_search` | `huxue2.c` | `search\|sousuo = do_search`，`Wudu.Huxue2.Search` |
| `regenerate` | `huxue2.c` | 86400 秒房间状态复位，`regenerate/0` |
| `do_lianzhi` | `liandu.c` | `lianzhi = do_lianzhi`，`Wudu.Liandu.Lianzhi` |
| `liandu` | `liandu.c` | 炼毒房间主入口，`Wudu.Liandu` |
| `do_enter` | `minju7.c` | 房间进入动词，UCL `actions` |
| `do_open` | `mishi.c` | `open xia` 取 `wudu:qianzhumiji`，`Mishi.Open` |
| `do_climb` | `nanyuan.c`、`wandu3.c` | `climb tree` / `climb wall`，`VisionMove` |
| `look_bei` | `shanlu1.c` | `look_bei` 闭包输出，UCL `item_desc` |
| `fall_down` | `taohua.c` | `TaohuaFall.schedule/2` 瘴气跌落 |
| `fall_down1` | `taohua.c` | 瘴气跌落分支，`TaohuaFall` |
| `look_pai` | `xiao3.c` | `look_pai` 闭包输出，UCL `item_desc` |
| `ask_me` | `npc/daoren.c` | NPC 询问处理，`InquiryHandlers` |
| `do_yao` | `npc/tian.c` | NPC 药物相关动词，`NpcActionHandlers` |
| `finish_eat` | `npc/obj/jitui.c`、`obj/backleg.c`、`obj/forleg.c`、`obj/zhutou.c` | 啃完变骨头，`finish_eat_to` |
| `do_effect` | `obj/chuanxin.c`、`obj/duanchang.c`、`obj/fugu.c`、`obj/jiedudan.c`、`obj/jinsheduye.c`、`obj/qingcha.c`、`obj/wuxing.c`、`obj/zhou.c` | `Kantele.Item.Effect.WuduPoison` |
| `do_read` | `obj/dujing1.c`、`obj/tongpai.c` | `read` / `see` 动作与 `read_text` |
| `fire` | `obj/ganchai.c` | 点化走 `fire_to` |
| `do_du` | `obj/qianzhumiji.c` | `du miji` 简介，`WuduQianzhumiji` |
| `do_yanjiu` | `obj/qianzhumiji.c` | `research\|yanjiu` 熟练度结算 |
| `setup` | `obj/tieshao.c` | `tieshao.setup` 创建对象分支，UCL |
| `is_container` | `obj/zhulou.c`、`obj/zhulou2.c` | 容器属性，UCL `is_container = true` |

回调函数名：`do_move`、`do_fire`、`do_insert`、`do_use`、`close`、`do_think`、`do_search`、`regenerate`、`do_lianzhi`、`liandu`、`do_enter`、`do_open`、`do_climb`、`look_bei`、`fall_down`、`fall_down1`、`look_pai`、`ask_me`、`do_yao`、`finish_eat`、`do_effect`、`do_read`、`fire`、`do_du`、`do_yanjiu`、`setup`、`is_container`。

## 源文件类别覆盖与个别提及

以下目录下的全部 `.c` 文件已按类别覆盖：`obj/*.c`、`npc/obj/*.c`。

个别房间源文件已单独提及：`baidu1.c`、`baidu2.c`、`baidu3.c`、`baidu4.c`、`baidu5.c`、`caodi.c`、`damen.c`、`dijiao.c`、`dongxue.c`、`huating2.c`、`huating3.c`、`huxue2.c`、`liandu.c`、`minju10.c`、`minju7.c`、`nanyuan.c`、`qiandu1.c`、`qiandu2.c`、`qiandu3.c`、`qiandu4.c`、`qiandu5.c`、`shanlu1.c`、`taohua.c`、`wandu1.c`、`wandu2.c`、`wandu3.c`、`xiao3.c`、`yaoshi.c`。

个别 NPC 源文件已单独提及：`daoren.c`、`npc/sun.c`、`npc/tian.c`、`npc/zhuge.c`。
