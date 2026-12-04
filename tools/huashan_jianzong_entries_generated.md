### 2.153 华山剑宗 (Huashan Jianzong) — 丛不弃 (Cong Buqi)

**师父**：丛不弃
**位置**：华山剑宗（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/huashan/`，跨区借用 `create_family("华山剑宗")`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "huashan_cong_buqi")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/cong-buqi.c`

#### 加入条件 (`apprentice` 块)

- LPC `cong-buqi.c` `attempt_apprentice(object ob)` 直接拒绝，**不调用 `permit_recruit(ob)`**：
  `command("say 老夫不想收徒。");` + `return;`；不收任何徒弟。
  JSON `permit_recruit_first=false`, `permit_recruit_called=false`（解析标记，实际不生效）。
  UCL 无 `apprentice` 块，无 min_exp/min_skills/shen/gender 数值门控。
  门神：LPC 直接拒绝，丛不弃不收任何徒弟。

> 丛不弃为华山剑宗第十三代弟子（gen 13，shen_type=-1 阴面，职业 swordsman，LPC/UCL 均位于 `kungfu/class/huashan/` 但 `create_family("华山剑宗")`，跨区借用）。**不收徒**（LPC `attempt_apprentice` 直接拒绝，不调用 `permit_recruit`）。UCL 有 `teach` 块（12 项武功，gongxian=0，family="华山剑宗"），但受 LPC 门控不生效；无 `ask_*`/`inquiries` 绝招授予，无特殊问询。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| unarmed (拳脚) | 80 | 0 |
| sword (剑法) | 160 | 0 |
| force (内功) | 120 | 0 |
| parry (招架) | 160 | 0 |
| dodge (轻功) | 160 | 0 |
| literate (读书写字) | 50 | 0 |
| huashan_jian (华山剑法) | 160 | 0 |
| huashan_xinfa (华山心法) | 120 | 0 |
| huashan_quanfa (华山拳法) | 80 | 0 |
| huashan_zhangfa (华山掌法) | 80 | 0 |
| huashan_shenfa (华山身法) | 160 | 0 |

#### 丛不弃 (huashan_cong_buqi) 自身武功 (LPC `huashan/cong-buqi.c`)

| 武功 | 等级 |
|------|------|
| unarmed (拳脚) | 80 |
| sword (剑法) | 160 |
| force (内功) | 120 |
| parry (招架) | 160 |
| dodge (轻功) | 160 |
| literate (读书写字) | 50 |
| huashan-jian (华山剑法) | 160 |
| huashan-xinfa (华山心法) | 120 |
| huashan-quanfa (华山拳法) | 80 |
| huashan-zhangfa (华山掌法) | 80 |
| huashan-shenfa (华山身法) | 160 |

#### 不可学习 (no_teach)

- 无 `no_teach`（JSON 与 UCL 均无屏蔽武功）。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

- 无 `ask_*` 函数，无 `inquiry` 绝招授予，无特殊问询。

---

### 2.154 华山剑宗 (Huashan Jianzong) — 风清扬 (Feng Qingyang)

**师父**：风清扬
**位置**：华山剑宗（room ID 待 clone_lib.ucl 与 room 文件核对；LPC 源码位于 `kungfu/class/huashan/`，跨区借用 `create_family("华山剑宗")`）
`**数据文件**：`data/world/clone_lib.ucl` (characters "huashan_feng")`
**LPC 源码**：`/c/files/git/mud/kungfu/class/huashan/feng.c`

#### 加入条件 (`apprentice` 块)

- LPC `feng.c` `attempt_apprentice(object ob)` 自定义分支，**不调用 `permit_recruit(ob)`**：
  若玩家 `family/family_name == "华山派"` 或 `== "华山剑宗"` →
    `command("say 走开！华山的弟子我一概不见。");` + `return;`（华山门下弟子走开）；
  其余人 → `command("say 我不收徒，你另请高明吧。");`（拒收）。
  JSON `permit_recruit_first=false`, `permit_recruit_called=false`（解析标记，实际不生效）。
  UCL 无 `apprentice` 块，无 min_exp/min_skills/shen/gender 数值门控。
  门神：LPC 直接拒绝，风清扬不收任何徒弟（华山门派弟子走开，其余人「我不收徒，你另请高明吧。」）。

> 风清扬为华山剑宗长老（gen 0，shen_type=1 正派，职业 null，绰号「剑气冲霄」，LPC/UCL 均位于 `kungfu/class/huashan/` 但 `create_family("华山剑宗", 0, "高人")`，跨区借用）。**不收徒**（LPC `attempt_apprentice` 直接拒绝，不调用 `permit_recruit`）。UCL 有 `teach` 块（15 项武功，gongxian=0，family="华山剑宗"），但受 LPC 门控不生效；通过 `accept_ask`/`inquiries` 授予绝招 独孤九剑九式（破剑式/破刀式/破枪式/破鞭式/破索式/破掌式/破箭式/破气式）；UCL `no_teach` 屏蔽独孤九剑 max_level=100；`recognize` 块开放 sword/dugu-jiujian 白名单（shen -100000..100000、weiwang<=10000、int>=39、sword>=100）。

#### 可学习武功 (`teach_skills`)

| 武功 | 可教上限 | 消费贡献度 |
|------|----------|----------|
| force (内功) | 300 | 0 |
| zixia_shengong (紫霞神功) | 300 | 0 |
| huashan_xinfa (华山心法) | 280 | 0 |
| dodge (轻功) | 300 | 0 |
| feiyan_huixiang (飞燕回翔) | 300 | 0 |
| parry (招架) | 320 | 0 |
| sword (剑法) | 320 | 0 |
| dugu_jiujian (独孤九剑) | 320 | 0 |
| strike (掌法) | 280 | 0 |
| hunyuan_zhang (混元无极掌) | 280 | 0 |
| cuff (拳法) | 280 | 0 |
| poyu_quan (破玉拳) | 280 | 0 |
| literate (读书写字) | 280 | 0 |
| martial_cognize (武学修养) | 320 | 0 |

#### 风清扬 (huashan_feng) 自身武功 (LPC `huashan/feng.c`)

| 武功 | 等级 |
|------|------|
| force (内功) | 300 |
| zixia-shengong (紫霞神功) | 300 |
| huashan-xinfa (华山心法) | 280 |
| dodge (轻功) | 300 |
| feiyan-huixiang (飞燕回翔) | 300 |
| parry (招架) | 320 |
| sword (剑法) | 320 |
| dugu-jiujian (独孤九剑) | 320 |
| strike (掌法) | 280 |
| hunyuan-zhang (混元无极掌) | 280 |
| cuff (拳法) | 280 |
| poyu-quan (破玉拳) | 280 |
| literate (读书写字) | 280 |
| martial-cognize (武学修养) | 320 |

#### 不可学习 (no_teach)

- `dugu_jiujian (独孤九剑)` — UCL `no_teach` 块 max_level=100，check=feng_lonely_sword：LPC `no_teach` 闭包 `(: teach_lonely_sword :)`（GAP #739）：已会独孤九剑 >100 时拒绝授艺，首次授艺前置 temp + 两句台词。


#### 绝招授予 (`ask_skill1`–`ask_skill4`) / `inquiry`

  1. `破剑式` → UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 sword），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。
  2. `破刀式` → UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 blade），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。
  3. `破枪式` → UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 staff），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。
  4. `破鞭式` → UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 hammer/club/dagger），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。
  5. `破索式` → UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 whip），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。
  6. `破掌式` → UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 unarmed/finger/claw/strike/hand/cuff），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。
  7. `破箭式` → UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 throwing），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。
  8. `破气式` → UCL `inquiries` `sect_master_unlock_perform` 授予 `dugu-jiujian/po`（武器类型 force），`min_potential=10`，`random_success=true`，`improve_skills=[sword, dugu-jiujian, martial-cognize]`。

---
