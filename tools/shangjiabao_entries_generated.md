### 2.155 商家堡 (Shangjiabao) — 商老太 (Shang Laotai)

**师父**：商老太
**位置**：商家堡（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/shang/`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "shang_tai")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/shang/tai.c`

#### 加入条件 (`apprentice` 块)

- LPC `tai.c` `attempt_apprentice(object ob)` 首行 `if (! permit_recruit(ob)) return;`；
  `shang.h::permit_recruit(object ob)` 恒 `command("say 我商家堡武功脱胎于八卦门，不对外收徒。");` + `return 0;`，
  故 `attempt_apprentice` 直接 return，**不收任何徒弟**（后续「商剑鸣/商老太/商宝震」名字检查、`recruit`、class=fighter 继承等分支在运行时不可达）。
  JSON `permit_recruit_first=true`, `permit_recruit_called=true`（解析标记；实际 permit_recruit 恒 0，不生效）。
  UCL `apprentice` 块：`deny_all = true`，`deny_msg = "我商家堡武功脱胎于八卦门，不对外收徒。"` —— 无条件回绝所有玩家拜师，无 min_exp/min_skills/shen/gender 数值门控。
  门神：LPC `permit_recruit` 恒 0 与 UCL `deny_all=true` 双重不收徒，商老太不收任何徒弟。

> 商老太为商家堡第三代弟子（gen 3，shen_type=-1 阴面，职业 fighter，女性，绰号「八卦刀」商剑鸣夫人，`create_family("商家堡", 3, "堡主夫人")`，LPC/UCL 均位于 `kungfu/class/shang/`）。**不收徒**（LPC `shang.h::permit_recruit` 恒返回 0 → `attempt_apprentice` 直接拒绝；UCL `apprentice { deny_all = true, deny_msg="我商家堡武功脱胎于八卦门，不对外收徒。" }` 兜底门控）。UCL 有 `teach` 块（21 项武功，gongxian=4，family="商家堡"），但受 LPC/UCL 门控不生效；通过 `inquiry` 绝招授予 4 项绝招（劈卦拳/背心钉/犀牛望月/天残剑诀），均要求 商家堡 门徒且 shen 达标；`no_teach` 屏蔽 bagua-dao（夫君商剑鸣亲授）+ wai-bagua（经验/标记闭包解锁）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force | 160 | 4 |
| shangjia_neigong | 160 | 4 |
| parry | 160 | 4 |
| wai_bagua | 160 | 4 |
| dodge | 160 | 4 |
| bagua_bu | 160 | 4 |
| unarmed | 140 | 4 |
| tan_tui | 140 | 4 |
| strike | 160 | 4 |
| bagua_zhang | 160 | 4 |
| cuff | 160 | 4 |
| bagua_quan | 160 | 4 |
| sword | 140 | 4 |
| quemen_jian | 140 | 4 |
| blade | 180 | 4 |
| bagua_dao | 180 | 4 |
| shangjia_dao | 160 | 4 |
| throwing | 160 | 4 |
| jinbiao_jue | 160 | 4 |
| literate | 200 | 4 |
| martial_cognize | 160 | 4 |

#### 商老太 (shang_tai) 自身武功 (LPC `shang/tai.c`)

| 武功 | 等级 |
|------|------|
| force | 160 |
| shangjia-neigong | 160 |
| parry | 160 |
| wai-bagua | 160 |
| dodge | 160 |
| bagua-bu | 160 |
| unarmed | 140 |
| tan-tui | 140 |
| strike | 160 |
| bagua-zhang | 160 |
| cuff | 160 |
| bagua-quan | 160 |
| sword | 140 |
| quemen-jian | 140 |
| blade | 180 |
| bagua-dao | 180 |
| shangjia-dao | 160 |
| throwing | 160 |
| jinbiao-jue | 160 |
| literate | 200 |
| martial-cognize | 160 |

#### 不可学习 (no_teach)

- `bagua-dao` — LPC `set("no_teach/bagua-dao")`：`"八卦刀需由我夫君亲自传授。"`，逐字拒绝，无条件屏蔽（八卦刀由夫君商剑鸣亲授）。
- `wai-bagua` — UCL `no_teach` 闭包 unlock（mark=`can_learn/shanglaotai/wai-bagua`，min_exp=100000）：已持 mark 或 combat_exp>100000 放行（替夫君传「外八卦神功」），否则「你此时功力太浅，还是先学一些入门功夫吧。」


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `劈卦拳` → UCL `inquiries` 绝招授予 `bagua-quan/gua`（招式 cuff），`min_gongxian=100`，`max_shen=-10000`，`cost_gongxian=100`，`min_levels force=100/bagua_quan=70`，`family_deny="与我商家堡素无来往，何出此言？"`。LPC `ask_skill1`：商家堡门徒、gongxian≥100、shen≤-10000、force≥100、bagua-quan≥70 → `improve_skill(cuff/bagua-quan/martial-cognize, 1500000)`、`set can_perform/bagua-quan/gua`、`add gongxian -100`，学会「劈卦拳」。
  2. `背心钉` → UCL `inquiries` 绝招授予 `bagua-zhang/ding`（招式 strike），`min_gongxian=150`，`max_shen=-20000`，`cost_gongxian=150`，`min_levels force=120/bagua_zhang=80`，`family_deny="与我商家堡素无来往，何出此言？"`。LPC `ask_skill2`：商家堡门徒、gongxian≥150、shen≤-20000、force≥120、bagua-zhang≥80 → `improve_skill(strike/bagua-zhang/martial-cognize, 1500000)`、`set can_perform/bagua-zhang/ding`、`add gongxian -150`，学会「背心钉」。
  3. `犀牛望月` → UCL `inquiries` 绝招授予 `tan-tui/wang`（招式 unarmed），`min_gongxian=350`，`max_shen=-25000`，`cost_gongxian=350`，`min_levels force=150/tan_tui=120`，`family_deny="与我商家堡素无来往，何出此言？"`。LPC `ask_skill3`：商家堡门徒、gongxian≥350、shen≤-25000、force≥150、tan-tui≥120 → 绝招授予，学会「犀牛望月转回还」。
  4. `天残剑诀` → UCL `inquiries` 绝招授予 `quemen-jian/can`（招式 sword），`min_gongxian=60`，`max_shen=-5000`，`cost_gongxian=60`，`min_levels force=120/quemen_jian=80`，`family_deny="与我商家堡素无来往，何出此言？"`。LPC `ask_skill4`：商家堡门徒、gongxian≥60、shen≤-5000、force≥120、quemen-jian≥80 → 绝招授予，学会「天残剑诀」。

---
