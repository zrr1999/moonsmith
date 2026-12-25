# 固定验证案例

此目录保存需要长期复用的具体输入及必要预期。每个案例包含 TOML 元数据和一份源码，
由对应语言的验证入口直接发现和消费。普通生成性质、判定反例、重放和
超时场景就近放在所属模块的测试中，不再维护外层 corpus 清单。

```text
cases/
  README.md
  moonbit/
    <case-id>/
      case.toml
      main.mbt
  spore/、spore-patterns/ 或 spore-uniform/patterns/
    <case-id>/
      case.toml
      main.sp
  spore-static/ 或 spore-uniform/static/
    accept/ 或 reject/
      <case-id>.toml
      <case-id>.sp
```

案例按语言组织，ID 保持稳定，同一输入可供多个测试使用。源码是被测输入，不加入
`moon.work`，不随发布库打包；执行时在忽略的 `runs/` 中准备工程并追加记录。
历史回归尽量只保留触发所需的代码，归约演示保留较大的原例；不为每例创建空构建文件、
独立 README 或执行脚本。

## Spore 固定参考

[标量基础组](spore/)和[模式与证据组](spore-patterns/)都使用手写的纯计算程序。`case.toml` 只接受 `kind = "spore-scalar"` 和
`expected_stdout`，后者是带末尾 LF 的规范十进制整数或小写布尔值，例如 `"42\n"`。
从表达式独立推导预期，不从某个被测后端复制输出。例如 `wide-square` 计算 (2⁶⁴ + 1)²，
`capture-before-shadow` 在遮蔽前捕获 50，调用时传入 8，结果为 42。

第二组参考 [Spore 语义规则](https://github.com/spore-lang/spore-spec/blob/3f82c52d5767bb104bc9d51f4a4e14666afd0b69/spec/semantics.md)，
独立编写 `main` 和预期。分组运行，避免把自举解释器尚未支持的构造混入原来的三方基线。

| 案例 | 检查点 | 预期推导 |
| --- | --- | --- |
| `guarded-capture` | `match` 守卫提供非零证据，闭包捕获除数 | −29 = (−6) × 5 + 1，零分支返回 1，合成 51 |
| `tuple-shadow` | 按旧规则短路，失败分支恢复外层同名绑定 | 整除得 6，余数非零和除数为零分别取外层 5、7，合成 657 |
| `ordered-generic` | 泛型构造器、重叠模式与守卫失败后继续匹配 | 零、负数、正数和关闭分支分别得 6、2、4、0，合成 624 |
| `recursive-digits` | 自定义归纳类型沿尾部结构递归 | 从左到右读入 3、8，得 38 |
| `erased-remainder` | 具名条件证据传入擦除参数 | −(2⁶⁴ + 1) 除以 −7 的余数为 4，零分支取 8，合成 48 |
| `default-record` | 记录默认模式与显式零模式 | 通过时分别取余数 3 和零分支 8，未通过时取字段 5，合成 385 |
| `inferred-index` | 闭包读取从记录类型推断的布尔索引 | 假、真分别选择 9、4，合成 94 |

[严格元组组](spore-uniform/patterns/)单独运行，不替换公开 Alpha.2 的参考。
新版 `tuple-shadow` 构造元组时比较外层 `x` 与 `n`，成功后用内层 `x` 作除数，结果仍为 657。
`strict-subject` 用本地 `Ref` 记录求值顺序：两个主语分量记下 1、2，第二臂的守卫即使首项为假，
后项仍记下 3。兜底臂读到 123，无需外部输入。

[实验入口](../modules/cli/README.md#spore-实验入口)的 `regress` 逐一读取非隐藏条目，
拒绝空集合、未知字段、无效预期和缺失或空白源码。两种模式共用同一份参考值，预期不发给被测程序。
指定可信的编译器路径运行 `SPORE=/absolute/path/to/spore mise run test-spore`；三方重跑和规模结果见
[Spore 验收记录](../docs/spore-validation.md)。

## Spore 静态参考

[静态组](spore-static/)按 [spore-spec 的目录约定](https://github.com/spore-lang/spore-spec/tree/3f82c52d5767bb104bc9d51f4a4e14666afd0b69/spec/conformance)
独立编写。`empty-alias` 在具名分支中有可用的 `Empty` 证据，`no-empty` 没有；
`one-proof` 的局部别名和参数指向同一项，`two-proofs` 的两个独立参数按旧规则使证据搜索有歧义。
这四例不要求动态入口，均可直接使用公开 Alpha.2 CLI 检查。

[有序证据组](spore-uniform/static/)的 `two-proofs` 要求自动补全选第一个参数 `z`；
`second-proof` 要求用 `refl` 把它当作第二个参数 `a`，应拒绝。`sibling-proof` 也应拒绝：
构造元组时，前项的非零测试还不能为后项的取余运算提供证据。

[静态入口](../modules/cli/README.md#spore-静态检查)先读 `accept` 再读 `reject`，目录决定预期。
非隐藏条目按同名 `.sp` 和 `.toml` 配对，ID 不跨目录重复。`rules` 是非空规则 ID 列表；
接受例可用 `[[binding]]` 指定不重复的 `name` 和精确 `type`，`[context]` 可指定 `user_module`
或 `standard_module` 之一。外部目录由调用者提供，不作为安装依赖。入口只核对静态声明，
不校验规则注册表、语法金树或 `implementation-defined` 的契约选择。

## MoonBit 元数据与执行

`main.mbt` 是固定的源码文件名。`case.toml` 的 `kind` 标明当前消费方式，其他字段只保存
该输入实际需要的条件。复杂判定由测试代码调用已有 Engine 和语言适配器实现。

| kind | 必要条件与实际入口 |
| --- | --- |
| `reference-output` | `source` 保留上游来源，`reported_compiler` 可选；`configurations` 和完整 `expected_stdout` 由[历史参考测试](../modules/cli/src/app/regression_wbtest.mbt)执行和判定，空输出写空字符串 |
| `reduction` | 保存生成器来源、种子和生成预算；[归约测试](../modules/cli/src/app/reduction_wbtest.mbt)先核对生成源码与快照，再运行已有受控故障注入、成本检查、独立确认和重放 |
| `differential` | 保存源码、报告版本、配置对及预期现象；目前仅保存候选材料，尚未接入对应受影响工具链与观察协议 |

测试直接读取 `cases/moonbit/` 下的案例目录，按 Host 的确定排序遍历，忽略隐藏条目。
新增或重命名案例无需维护路径清单。未知种类、缺失元数据、缺失或空源码明确报错；
必需的参考或归约案例集为空时失败。参考预期中的未知字段、未知配置和重复配置在该例编译前拒绝。
种类描述实际消费方式，目录数量和案例数量不属于测试契约；新增消费方式应同时接入实际测试。

归约输入是生成器导出的完整源码快照，测试只统一末尾换行为一个 LF 后逐字核对。
测试使用记录的生成参数取得 `CompleteProgram`，核对发射源码与快照一致后才进入归约，
不把任意外部源码伪装为生成记录或已解析的 AST。
生成器修订字段保留原导出来源，实际重跑还需通过快照核对。归约与重放沿用已有运行材料格式，
原例和已完成执行记录不覆盖；候选预算仍使用现有默认值。

## 当前材料与验证范围

| 材料 | 当前结论与边界 |
| --- | --- |
| [#1006](moonbit/moonbit-docs-1006/case.toml) | 字符串尾部模式输出 `n`；上游讨论指向 core 修复 |
| [#1070](moonbit/moonbit-docs-1070/case.toml) | 正零的 Int64 位表示为 `0` |
| [#1266](moonbit/moonbit-docs-1266/case.toml) | 管道向 tuple struct 传参正常编译且无输出；旧版真实复现与当前回归分别记录 |
| [#1326](moonbit/moonbit-docs-1326/case.toml) | UInt 可选值与移位的历史差分候选；待接入受影响工具链与观察协议 |
| [生成快照](moonbit/reduce-root-call/case.toml) | 实际导出的 128 节点输入，通过现有受控注入验证缩减、确认和重放 |

历史参考入口按每例的配置执行，复用 `toolchains/moon` 与 Engine 的明确预期判定，
保存工具链、平台、命令、原始观察及报告。某例预期不满足时继续其余案例并汇总失败。
来源及旧版真实复现见[历史验收记录](../docs/historical-regressions.md)。

验证目标与文件目录分别维护：

| 验证目标 | 预言机与证据 |
| --- | --- |
| 已知输入暴露问题 | 固定输入在指定工具链下满足明确预期或出现目标异常；当前正常参考检查与旧版真实复现分别报告 |
| 生成机制发现问题 | 同一个生成程序在不同配置下的有效结果存在分歧，无需与历史源码逐字一致；历史归因还需独立证据，当前没有自动归因实现 |
| 归约保留失败 | 每个候选提供新证据，满足会话冻结的[失败判据](../fps/FP-0004-engine-execution-contract.md#term-failure-predicate)，并改善同一成本顺序 |
| 基础行为与批量验收 | 生成合法性、预算、判定、重放和执行失败由模块行为测试覆盖；样本规模及完整矩阵以[申报书](../docs/project-proposal.md#预期验收产物)和实际批跑报告验收 |

纯算法使用显式种子和预算。批量验收目标见[申报书](../docs/project-proposal.md#预期验收产物)，
参数使用根目录的
[任务配置](../acceptance.toml)，执行与材料说明见 [CLI 模块](../modules/cli/README.md#任务配置)，
不为每个随机样本在此建立固定案例。
算法孵化、对比与可视化归 Spore Lab 仓库，本仓库保留产品回归和真实工具链验收。

## 检查与来源

`mise run test` 包含直接发现、元数据反例、历史参考与归约重放检查。聚焦运行：

```shell
moon test modules/cli/src/app/cases_wbtest.mbt modules/cli/src/app/regression_wbtest.mbt --target native
moon test modules/cli/src/app/reduction_wbtest.mbt --target native
```

历史参考案例仍按各自声明的 native debug、native release、wasm-gc debug 执行。
批量任务可另选完整五配置。

历史程序依据公开问题独立编写，生成快照记录实际生成条件，均使用本仓库的 GPL-3.0-only
许可证。引入第三方原始源码时保留来源与许可。真实工具链、受控注入和模型观察分别报告，
执行记录与既有生成案例格式继续独立维护。
