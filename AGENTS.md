# 仓库协作约定

本仓库是正式维护的规范化工程仓库。已确立的依赖管理、配置格式、检查入口和发布流程
都是必须遵守的工程约定，不因开发阶段、交付压力或外部依赖暂未就绪而失效。

- 先读 [README](README.md) 和[项目申报书](docs/project-proposal.md)，核实当前实现状态。
- 文档统一使用 Markdown，架构图使用 Mermaid。更新原文，不维护并行的 Typst 或 PDF 源稿。
- 不创建 `scripts/` 目录。开发命令使用 [mise](mise.toml) 任务和上游工具；CI 专用的共享步骤放在
  `.github/actions/` 的本地 Action 中。
- `.agents/` 只存内部工作材料；其余文档都是正式文档。正式文档不得引用内部笔记或依赖其补充契约，采纳的结论核实后写入所属正式文档。
- 贡献指南只维护协作流程、检查入口和文档分工；具体 API、执行行为与约束由所属 FP 和模块 README 维护。
- 跨文档概念从[术语索引](docs/glossary.md)定位所属 FP 的定义；新定义按 FP-0000 登记 `defines` 和锚点，其他文档引用定义。
- 区分设计目标、已实现能力与实测证据；空包检查通过不等于产品验收通过。
- Engine 负责测试编排与判定；语言适配器负责程序表示、语义和归约候选；Host 负责进程和文件系统。
- 纯算法使用显式种子和预算；保留原始案例及追加式执行记录，不把异常候选直接称为编译器缺陷。
- 按 [贡献指南](CONTRIBUTING.md) 运行相关检查。公共行为变化同时更新架构及行为测试。
- 仅对已有设计未覆盖且有明确大影响面的新决定按 [FP-0000](fps/FP-0000-governance.md) 提案；文档纠错、恢复预期行为的意外 bug 修复和既定设计的实现不需要新提案。
- PR 标题使用英文，遵循 ZenDev 的 emoji、type 和可选 scope 格式；正文使用仓库模板。
- PR 正文聚焦问题、改动和必要影响，不写本地测试情况、命令、路径、CI 状态或操作流水；“影响与边界”仅按需补充兼容性、迁移要求、已知限制或关键取舍。
- 执行记录保留在 CI 或任务交付记录中，不写入 PR 正文。
- 交付到用户指定的终点。远端创建、推送、PR 和发布以当前任务明确授权的范围为准。

## 外部依赖与规范变更

- 外部依赖使用已发布的正式版本；固定提交时必须对应正式 release，不能用开发分支或
  未发布提交代替发布。需要新增上游能力时，按上游实现与评审、正式发布、本仓库升级适配的顺序推进。
- 外部依赖的能力、版本或发布状态不满足需求时，核实并报告具体缺口，继续可独立完成的工作。
  不得擅自引入临时替代实现、私有补丁或旁路脚本来绕过依赖条件。
- 不得为临时解决问题而降低或跳过检查、改写正式配置方式，或替换已标准化的命令、工具与流程。
- 确需调整既有规范或采用例外方案时，先说明原因、影响和替代方案，取得用户明确同意后再按
  正常变更流程实施；不得先做后报，也不得把临时方案伪装成既有规范。

## 仓库 Skills

按任务加载对应 skill；只有任务跨越职责边界时才组合使用，不要求每次执行全部流程。

| 任务 | Skill |
| --- | --- |
| 功能设计、FP 起草、实质修订与审阅、跨包修改或重构规划 | [moonsmith-change-planning](.agents/skills/moonsmith-change-planning/SKILL.md) |
| 评审工作区改动、提交或 PR | [moonsmith-code-review](.agents/skills/moonsmith-code-review/SKILL.md) |
| 新增或修复行为测试、回归测试 | [moonsmith-test-behavior](.agents/skills/moonsmith-test-behavior/SKILL.md) |
| 本地交付或已授权提交前检查 | [moonsmith-pre-submit-checks](.agents/skills/moonsmith-pre-submit-checks/SKILL.md) |

上述项目 skills 随仓库维护，无需个人安装。项目契约和检查命令保留在现有文档中，skills 按需引用。

## 外部 Skills

首次处理本仓库任务时，检查 ZenDev 对外提供的演进记录 skill
[`evolution`](https://github.com/zendev-lab/zendev/blob/main/skills/evolution/SKILL.md)
是否可用。先查看当前宿主的 skill 清单，再按需检查已配置的项目与用户 skill 目录，读取候选
`SKILL.md` 确认名称、来源和能力。装有 `zendev` CLI 或能运行校验器不等于安装了 skill；
无法确认时说明检测范围，不把未知说成未安装。

未找到时向用户推荐从官方仓库安装；同一会话推荐一次即可。可用 `vpx` 运行
[Skills CLI](https://github.com/vercel-labs/skills)，安装到用户目录：

```shell
vpx skills add zendev-lab/zendev -g --skill evolution
```

这是安装建议，不自动安装或升级，也不阻塞当前工作。仅在记录项目初始意图或真实方向
变化时加载 `evolution`，按其指引维护 `EVOLUTION.md`。FP 判断由本仓库的项目 skills
依据 FP-0000 的大影响门槛执行，并使用现有提案校验入口；普通修复无需新提案。
