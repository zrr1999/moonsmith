# MoonSmith CLI

通过[应用装配层](../../fps/FP-0001-workspace-modules.md#term-application-layer)连接 Engine、
MoonBit 适配器、宿主执行、案例存储和报告，提供有限差分测试任务与保存材料重执行。

开发调用方式见根目录的[使用说明](../../README.md#使用)。可执行程序无参数时只显示帮助，
`run` 启动有限任务，默认一个样本；`run --set seed_start=42` 指定起始种子，
`run --config acceptance.toml --set sample_count=10` 从文件读取并覆盖参数，
`replay <保存材料目录>` 追加一次重执行。配置字段统一通过 `--set` 覆盖，不另设专用参数。

从仓库根目录执行 `moon install ./modules/cli/src/cmd/moonsmith` 安装 native 命令，
位置与依赖要求见[安装说明](../../README.md#安装)。完整工作区提供内部模块，不要求其先发布到 registry。
安装后的二进制可以在其他目录执行，输出位置仍按任务配置的来源解释。

## 应用装配

`cmd/moonsmith` 拥有参数解析、帮助、终端输出与退出码，只依赖 app 与 Host。
`app` 装配生成、执行、比较与保存；`toolchains/moon` 定义执行矩阵；`host` 封装进程和文件系统；
`artifacts` 维护原案例与追加记录；`report` 只渲染传入数据。支持 macOS 与 Linux native 宿主。

```mermaid
flowchart LR
    CLI[CLI] --> App[app]
    App --> Language[MoonBit 程序与候选]
    App --> Compiler[toolchains/moon]
    Experiment[examples/spore] --> App
    App --> Spore[Spore 程序、观察协议与候选]
    App --> Targets[toolchains/spore]
    Targets --> Host
    Compiler --> Host[Host 进程与文件系统]
    App --> Engine[Engine 判定与搜索]
    App --> Store[artifacts]
    Store --> Host
    App --> Report[report]
```

app 包的行为测试直接发现[固定案例](../../cases/README.md)，按 `case.toml` 中的 `kind`
选择适用输入，无需外层清单。未知种类、缺失材料及必需案例集为空时明确失败。
历史参考案例复制源码后复用工具链执行和 Engine 的明确预期判定，在 `runs/` 保存独立记录。
归约案例先核对生成快照，再接入现有受控注入、确认与重放；原输入保持不变。
生成性质、模型观察、重放和超时场景在相应模块行为测试中检查。固定差分候选尚待接入对应工具链与
观察协议。批量任务的参数与运行材料见下文的任务配置说明。

## 差分执行与存证

`app.run_differential(seed?, generator?, ...)` 接通模板生成、多配置执行、Engine 比较和版本 2 存证。
默认使用 `template-rules-v2`，记录 `GeneratedProgram` 返回的实际生成器版本；
库调用可选择保留的标量版本，固定归约案例按元数据中的原版本生成并核对快照。
省略种子时从系统熵选择 Int 值；显式种子优先，熵不可用时报告错误，不回退到固定种子。
生成器取得显式值，案例与失败报告保留该值。库调用可指定生成预算与执行超时。
默认三配置全部尝试，库参数 `planned` 允许从下表选择至少两个不同配置并保留顺序；
分歧不会提前终止执行，失败成员保留在计划及观察中。

| 配置 | 构建目标与模式 | 执行器 | 默认启用 |
| --- | --- | --- | --- |
| `native-debug` | native debug | 生成的可执行文件 | 是 |
| `native-release` | native release | 生成的可执行文件 | 是 |
| `wasm-gc-debug` | wasm-gc debug | `moonrun` | 是 |
| `wasm-debug` | wasm debug | `moonrun` | 否 |
| `js-debug` | js debug | `node` | 否 |

JS 配置需要宿主已安装 Node.js。执行器缺失作为 Host 错误保存，不产生可比较结果，
其余配置继续执行。配置顺序不依赖工具链探测结果，不自动替换或跳过计划成员。

原始分歧保存后自动归约：`CompleteProgram` 提供结构缩减和 Int 常量归零两项操作，Engine 的
`Reducer` 按固定顺序枚举，接受后从新程序重新开始，保持首次分歧的配置对。
候选与确认必须使用各自的新执行证据；另一对配置的分歧、编译拒绝、超时或非规范输出
不能替代原判据。
候选按节点数、整数常量绝对值之和、源码 UTF-8 字节数的字典序严格改善。
`reduction_limit` 默认 16、允许 `0..64`，只计提交给会话的候选；
搜索结束后另做一次独立确认。每次执行均使用新目录并保存原始观察，归约结果和预算写入
原始尝试目录的版本 3 `reduction.json`，同时保存成本标识、前后成本及搜索与独立确认的耗时。
计时从搜索会话创建前开始，到确认处理或操作错误结束为止，包含候选与确认的存证，
不包含原始执行、归约摘要保存和后续重放；Host 使用 macOS、Linux 的 `CLOCK_MONOTONIC`。
摘要按完整成本判断是否改善，节点数相同的 Int 简化也能展示已确认产物。
摘要还显示节点移除比例与耗时；不同成本分量的改善不合并为一个百分数。
确认失败或证据不足时标为未确认，不展示为已确认的缩减结果。
输出差分归约只处理有效输出分歧，不把比较未完成当作输出差异，也不保证最小性。

工具链库提供 `native_constructor_assessment` 和 `native_constructor_predicate`，使用
`moonbit-native-undeclared-constructor/1` 识别 native release 的未声明构造器变量诊断，
覆盖 Clang 的 `use of undeclared identifier` 和 GCC 的 `undeclared (first use in this function)`。
目标要求退出 255、至少一条错误且所有错误均属于该模式，同时 native debug 与 wasm-gc debug
构建和执行成功，输出等于调用方提供的控制值。缺失、重复或截断证据为不确定，其他错误和
失败的控制组不能保持目标；注入输出不参与该 Oracle。

`run_differential` 在原始比较为 `Incomplete` 且满足该判据时自动归约。调用方以当前候选的
两组有效控制输出一致为前提取得控制值，不调用参考求值器，也不要求沿用原程序的输出值。
搜索与输出差分归约共用预算、候选调度和独立确认流程；缺少要求的配置或不满足判据时不启动。
候选及确认仍追加现有尝试记录，原始尝试旁的本地 `build-reduction.md` 保存判据身份、成本、
候选接受情况、停止原因和确认关联。该 Markdown 记录不是新的版本化归档协议。
原始 `Incomplete` 及任务计数保持不变，存证成功时退出码仍为 `3`；操作或保存错误返回 `1`。

库参数 `equivalent_variants=true` 或任务字段 `execution.equivalent_variants=true`
开启等价变换检查，默认关闭。每个生成样本执行原程序、Int 加零或 Bool 双重否定、常量真分支
包装三份程序；语言适配器完整检查变换程序，生成预算仍描述原程序，变换可以增加节点与深度。
所有程序沿用同一配置计划与输出协议，应用层给观察加上 `original/`、`equivalent-1/`、
`equivalent-2/` 前缀后交由 Engine 比较，不调用参考求值器。任意两个有效结果不同记为
`Difference`，无分歧且全部取得有效结果才记为 `Consistent`，其余为 `Incomplete`。
某个成员未完成不掩盖已有分歧；操作或保存失败另外记录并优先返回 `1`。

原始尝试旁的 `equivalents.md` 保存关系、总体比较、有效结果数及各程序的尝试路径。
每份程序使用既有版本 2 尝试保存源码与原始观察，其自身的配置间比较不改写；
`DifferentialRun.equivalents` 提供运行时总体比较，`DifferentialRun.comparison()` 供调用者取得
启用后的总体结果，未启用时返回原始比较。任务样本也记录总体结果和所有程序的结果计数。
原始、候选及确认的每个组在案例下追加独立的 `groups/group-*/group.json`，作为整组重放入口。
组记录使用独立版本 1，关联成员身份、变换版本、配置、协议及各份源码和相对尝试目录；
复制完整案例后这些关联仍有效，旧案例和单程序尝试格式保持不变。

开启等价检查后，任何有效输出分歧进入组归约，包括单个成员内部的配置分歧。
固定首次分歧的“成员/配置”对与变换关系，缩减原程序后重新应用相同变换，执行整个候选组。
Engine 的通用归约器只接受保留原目标且严格降低组成本的候选；组成本按各成员的节点数、
整数常量量级和源码字节数分别求和后按字典序比较。一组计一次候选，默认 16、范围 `0..64`，
最佳组另外独立确认。原组目录的版本 1 `reduction.json` 保存目标、关系、候选和确认结果，
关联目录均相对于该组，摘要显示可整体重放的材料。无输出分歧时保留原程序的构建异常归约。

`replay GROUP_DIR` 在执行前核对全部成员源码、尝试、构建文件、运行时记录、所属案例、
配置与观察协议，拒绝未知格式、关系、缺失或不匹配材料。它执行全部保存源码并重新比较，
追加新的组和各成员尝试，不重新生成或归约。组重放采用当前工具链并提示已知版本变化；
`replay CASE_DIR` 和 `replay ATTEMPT_DIR` 继续执行对应的单份源码。

版本 2 案例保存原始源码、构建文件、观察协议、计划配置及有效预算。
`app.replay_differential` 读取保存的源码、`moon.mod`、`moon.pkg`、配置及观察协议，复制到
新的尝试目录执行，不重生成程序。不支持的格式、协议或配置在执行前拒绝。
原案例与已完成尝试不覆盖；尝试保存工具链、平台及原始观察，新的 `attempt.json`
最后独占写入，标志本次证据保存完成。
使用外部运行时的尝试另外保存版本 1 `runtimes.json`，记录 `moonrun --version` 和
`node --version` 的原始命令、状态与输出；同一运行时只探测一次。
运行时记录和报告保存后才写入 `attempt.json`，保存失败不能标为完整证据。
重放使用当前工具链和运行时；原执行的版本已知且发生变化时，终端摘要和报告提示运行时变化。
版本探测失败保留原始状态与输出，标明版本未知；旧尝试缺少运行时记录仍可重放，
但不能比较该版本。已保存的运行时记录格式不支持或身份重复时，在创建新尝试前拒绝。
重放也接受案例下的已完成尝试目录，核对保存的源码与构建文件后执行该候选，向原案例追加记录。
这是重放缩减结果的入口；它不重新归约、不重生成程序，也不恢复搜索进度。

两种入口返回 `DifferentialRun`，包含案例与尝试记录、各自目录、当前与原运行时探测、
原工具链探测及保存错误。
新生成运行的 `attempt` 始终指向原始执行，`reduction` 与 `build_reduction` 可选字段
分别提供输出差分归约和构建异常归约的摘要及产物位置；`group` 和 `group_reduction`
提供整组材料与组归约摘要。
归约操作错误或任一必要证据保存失败返回 `1`，原始分歧仍报告；确认不保持不改写原始比较结论。
`save_error` 非空时仍保留已经取得的观察与比较结论，调用者不能将它视为保存成功。
`app.describe_differential` 为 CLI 提供摘要：正常结果简短，异常展开结果与失败原因。
可选的 `on_plan` 回调在执行前给出实际计划配置，便于展示进度，不参与结果判定。
`run_differential` 的 `on_generated` 在完整程序通过内部检查后、保存前给出生成记录，
供任务统计使用；它不表示编译器已接受程序。
退出码及保存条件以 [FP-0003](../../fps/FP-0003-cli-workflows.md#结果与产物)为准。

`toolchains/moon.observe` 的 `build_timeout_ms` 与 `run_timeout_ms` 分别控制每次编译及运行，
默认 30000 与 2000 毫秒，允许范围均为 `1..600000`。无效值在执行前拒绝，实际值写入观察。
CLI 的默认值、TOML 文件和命令行覆盖共同确定实际预算。记录包含命令、输出上限、状态、原始输出，
以及 `moon version --all` 和 `uname -srm` 探测。Host 不快照整个环境。

每个配置先构建再执行，每个输出流上限 64 KiB。Host 通过已发布的 `moonbitlang/async`
收集输出并回收直接子进程，尚未实现进程树隔离与后代清理；不能将其当作任意源码沙箱。
stdout/stderr 按 UTF-8 文本保存，无效编码使用替换字符，记录实际命令与执行状态。

行为测试覆盖真实工具链、差分与不完整证据、保存失败、保存材料重执行、版本变化提示及 CLI
结果。受控注入和真实编译器异常分别标识。
执行检查的方法见[贡献指南](../../CONTRIBUTING.md#变更与验证)。

## Spore 实验入口

在本仓库工作区用 `moon run modules/cli/src/examples/spore --target native --` 加以下参数，
或对其编译成品传入相同参数。它与已安装的 `moonsmith` 命令分开；需要显式给出可信的
Spore 可执行文件路径，不从案例或环境自动选择编译器。

```shell
moon run modules/cli/src/examples/spore --target native -- "$SPORE" run int main.sp runs/spore
moon run modules/cli/src/examples/spore --target native -- "$SPORE" sample 0 100 48 runs/spore
moon run modules/cli/src/examples/spore --target native -- "$SPORE" sample 0 100 48 runs/spore spore-guards-v1
moon run modules/cli/src/examples/spore --target native -- "$SPORE" regress cases/spore runs/spore
moon run modules/cli/src/examples/spore --target native -- "$SPORE" regress cases/spore-patterns runs/spore
moon run modules/cli/src/examples/spore --target native -- "$SPORE" replay "$CASE"
```

双后端模式的首个参数是编译器路径。`run` 接受 `int` 或 `bool`，文件应为可信的单文件
纯计算程序。入口逐行输出 JSON，含案例目录、尝试目录和比较结果。退出码 0 表示完整且一致，
2 表示有效输出不同，3 表示证据不完整。参数、存储或身份探测失败时输出错误并返回 1，不报告比较成功。

`sample SEED COUNT NODES OUTPUT [GENERATOR]` 依次接收起始种子、数量（1–10,000）、
每份程序的节点上限、输出目录和可选[生成器](../spore/README.md#确定性生成)。省略时仍用
`spore-scalar-v1`（1–96 节点）。商余生成器使用 4–96 个节点：公开 Alpha.2 使用 `spore-guards-v1`，
严格元组使用 `spore-guards-v2`，对应的固定参考目录为 `cases/spore-uniform/patterns`。
同一批次在开始时探测一次目标身份，期间不得替换可执行文件。逐种子保存案例与执行记录，
不跳过失败的配置。批次有任一有效分歧返回 2，否则有未完成比较返回 3，全部一致返回 0。

`regress CASES OUTPUT` 按 Host 顺序读取[固定案例](../../cases/README.md#spore-固定参考)，
每例输出 ID、独立预期、`matched`、差分结果与尝试目录。所有配置均有有效结果且符合预期才匹配；
即使后端一致也可能不匹配。未匹配时继续其余案例，全部匹配返回 0，否则返回 1。
输入损坏或存储失败会终止批次。`replay` 只重做差分，不复查外部预期。

`spore-native` 运行 `build` 后执行临时成品，`spore-interp-rust` 运行 `check` 后执行
`run --interpret`。每次前置操作限时 30 秒，执行限时 2 秒，每条输出流限制 65,536 字节。
前置失败不执行该配置，另一配置仍保留自己的证据。进程预算不是沙箱。

版本 4 保存 `original.sp`、协议与计划；每次尝试独立保存 `main.sp`、命令、原始输出、报告、
编译器版本、平台和 `/usr/bin/shasum -a 256` 的二进制探测。临时成品不是重放输入。
`replay` 校验源码并使用显式选择的目标重新执行，不要求原生成器存在，也不执行记录中的命令。

### Spore 静态检查

`static` 只做 `Check`，不要求 `main`，不构建或执行被测程序。下例中 `tool` 是实验入口的编译成品。

```bash
"$tool" "$SPORE" static cases cases/spore-static runs/static
"$tool" "$SPORE" static sample 0 8 runs/static spore-evidence-v2
"$tool" "$DEV_SPORE" static cases cases/spore-uniform/static runs/uniform
"$tool" "$DEV_SPORE" static sample 0 8 runs/uniform spore-evidence-v3
"$tool" "$SPORE" static replay "$CASE"
"$tool" "$SPORE" static with-observer "$OBSERVE" "$COMMIT" cases "$STATIC_DIR" runs/static
```

`cases STATIC_DIR OUTPUT` 读取[静态案例](../../cases/README.md#spore-静态参考)，
`sample SEED COUNT OUTPUT [GENERATOR]` 按连续种子构造[证据对照组](../spore/README.md#静态证据对照)，
数量同样为 1–10,000。默认 `spore-evidence-v3` 按顺序选证明，`spore-evidence-v2` 保留旧版唯一性要求。
版本由调用者选择，不根据目标的版本或响应调整预期。每组 ID 为 `<generator>/<seed>`，`shape` 记录作用域路径和证明用途，
不作为判定依据。外部案例和旧版记录没有这项信息，摘要中为 `null`。
默认只用 `spore check --json main.sp`。在 `static` 后加
`with-observer OBSERVE COMMIT` 可同时指定开发版 `observe` 可执行文件和声明的完整小写提交号。
每个检查限时 30 秒，stdout 和 stderr 各限 65,536 字节。目标必须可信，批内不得替换。

普通输入由选中的每个目标独立检查；需要指定模块身份时只有观察器适用。只给 CLI 时，这类案例保留
`UnsupportedContext`，不把普通文件误当作对应模块。指定的绑定类型也只能由观察器提供。
每例或每组输出一行 JSON，含 `outcomes`、[逐项判断](../engine/README.md#判断与失败保持)、
`complete`、`verdict`、案例及尝试目录。全部匹配返回 0，有违反返回 2，仅有未完成而无违反返回 3；
三者均继续批次。输入、身份探测或存储错误终止并返回 1。静态发现不是动态输出差异，不进入 `reduce`。

版本 5 在 `case.json` 保存输入、预期和观察器计划，按成员顺序保存 `original-0.sp` 等源码。
每次尝试按相同序号隔离 `main.sp` 与可选 `request.jsonl`；`runtimes.json` 保存二进制摘要，
`attempt.json` 保存当前目标、平台、命令、进程结果与判断。`static replay CASE` 校验原始源码，
要求相同的观察器模式，在显式选择的工具上追加验证全部预期和关系，不需要原目录中的规范或原生成器。
旧 `spore-evidence-v1` 案例仍按保存的源码重放；用相同种子重新 `sample` 得到的是新版本的程序。

### 三方开发观察器

将编译器路径替换为 `observers DIRECTORY COMMIT`，其余操作相同。`DIRECTORY` 必须包含
从同一固定提交构建的 `observe_native`、`observe`、`observe_spore`，分别走原生、Rust 解释和
Spore 自举求值。`COMMIT` 是调用方声明的完整小写提交号，不是二进制来源证明。
此模式不使用发行版 CLI，也不要求安装开发工具链。

每个观察器独立运行一次 `Execute`，从 `request.jsonl` 读取同一份 `main` 请求，执行预算仍为 2 秒。
`observer.json` 保存声明的版本与[注入前的结果分类](../spore/README.md)，二进制摘要保存在
`runtimes.json`。选中尝试重放或归约时核对请求与源码。两个有效值不同即为分歧候选；
两方相同而另一方未覆盖或失败仍为 `Incomplete`。不补值、不投票，不跨协议重放。

### Spore 归约

对 `sample` 发现的分歧，用 `reduce ATTEMPT LIMIT` 指定原始尝试目录和 0–64 的候选预算。
`inject SEED NODES OUTPUT [GENERATOR]` 可另建受控案例：仅替换成功且符合协议的 Rust 解释输出，
原始 stdout 单独保留。命令使用相同的显式目标前缀，注入分歧仍返回 2，不计为真实发现。

归约按记录中的生成器、种子和预算恢复原程序，生成器未知或材料不符时拒绝归约，源码重放不依赖生成器。
先从原始观察核对分歧配置对，再重新执行以建立起点，
每个提交的候选独立执行。`reduction.json` 保存在新起点目录，关联选中记录、尝试、成本、
停止原因与独立确认。确认保持原分歧返回 0，否则为 3。用 `replay ATTEMPT` 可再次执行
确认目录中的材料，无需生成器。导入的任意源码可比较和重放，但不能通过生成器归约。

## 任务配置

`moonsmith run [--config FILE] [--set KEY=VALUE]...` 通过统一的
`app.run_task(filename?, settings?, on_progress?, on_plan?, on_sample?)` 执行有限种子范围。
文件允许只写需要修改的字段；`--config` 只接受一份文件，不自动搜索配置。
`--set` 使用相同字段名及 TOML 值语法，后设置的值优先，数组整体替换。
每个覆盖值只设置一个叶子字段；字符串和数组通常用 shell 单引号包裹，例如
`--set 'output.directory="runs/local"'`。不修改原文件。
根目录的 [acceptance.toml](../../acceptance.toml) 是完整示例：生成 1,000 个程序，每份程序执行
四后端的全部五配置。已完成的规模实验见[项目验收记录](../../docs/acceptance-validation.md)。

| 字段 | 含义与限制 |
| --- | --- |
| `name` | 非空任务名，只用于记录与呈现，默认 `differential` |
| `seed_start`、`sample_count` | 起始种子与正整数样本数，默认自动选择起点、一个样本；整个连续范围必须落在有符号 32 位整数内 |
| `generation.generator` | 已支持的生成器版本标识，默认 `template-rules-v2`；当前还支持 `template-rules-v1`，未知标识在生成前拒绝 |
| `generation` 预算 | `max_nodes`、`max_depth`、`max_attempts`，沿用[语言适配器预算](../moonbit/README.md)的校验 |
| `execution` | 至少两个不同的已支持 `configurations`，保留用户顺序；`build_timeout_ms`、`run_timeout_ms` 均为 `1..600000` |
| `execution.equivalent_variants` | 布尔值，默认 `false`；开启后比较原程序和两个等价变换程序，不增加样本数 |
| `execution.toolchains` | 已安装的 moon 目录列表，默认空，表示调用 `PATH` 中的 `moon`。每项指向一个目录，使用其中的 `bin/moon` 及其旁边的 `moonc`。多项时每个目录各生成一个任务 |
| `reduction.candidate_limit` | 每个发生分歧的样本的候选预算，范围 `0..64`，另外执行一次独立确认 |
| `output.directory` | 非空输出位置，默认 `runs`；文件中的相对值以实际配置文件目录为基准，默认值与 `--set` 相对值以调用目录为基准；绝对路径直接使用 |

优先级为默认值、显式文件、命令行覆盖，缺省字段沿用默认值。未知字段、错误类型、越界种子、
重复或不支持的配置及非法预算，在创建输出目录和生成前报错；不读取额外环境变量或执行配置中的命令。
省略起点时，在配置校验后从系统熵选取能容纳全部样本的范围；熵不可用时报告错误，不回退到固定种子。
每份程序调用现有 `run_differential`，保存实际生效的预算和完整执行计划，归约保留原失败判据。

每次运行在输出位置创建独立的 `task-<id>/`：

```text
task-<id>/
  task.toml                   # 使用文件时保存的原文副本
  effective.toml              # 包含实际种子、覆盖值和解析后的路径
  samples/
    0.json
    1.json
  cases/
    case-<id>/                 # 沿用既有案例、尝试和归约格式
  report.md
  summary.json
```

`on_plan` 在执行前给出计划副本，`on_progress` 显示完成进度，`on_sample` 在样本记录保存后给出
本次记录及已取得的 `DifferentialRun`（失败时可能没有运行对象），供 CLI 展示结果与错误。
`effective.toml` 是完整生效配置，可显式传给 `run --config` 发起同条件的新任务；
其中包含实际生成器版本，升级工具后仍按该标识解析；当前实现不支持的版本明确报错。
重新运行仍创建新任务，保存案例的 `replay` 则继续使用实际源码。

每个样本结束后独占写入一份带种子的记录；取得比较结果时链接原案例与原始尝试，操作失败时
保留错误，不伪造案例路径。单个样本的生成、执行或保存错误不阻止后续种子；
样本记录本身不能保存时停止，保留已有材料。`summary.json` 最后独占写入，是整个范围处理完毕
且报告保存成功的标记；缺少它时不能声称完整交付。批次没有并行、缓存或恢复执行功能。

汇总分别记录计划数、已尝试数、一致、分歧、比较未完成及发生操作错误的样本数。
操作错误可以与已经取得的比较结论重叠，不能把这几列直接相加作为分母。
版本 2 的样本与任务汇总另区分以下事实，所有成功比例保留计划样本数作为分母：

| 计数 | 判断依据 |
| --- | --- |
| 内部检查通过 | 生成器返回 `CompleteProgram`，不以外部编译结果替代内部检查 |
| 基线构建尝试 / 接受 | 选择了 `native-debug` 且实际取得构建观察 / 该构建正常退出；不选择基线时标为不可用 |
| 完整比较 | 全部计划程序与配置都取得规范的有效结果；可以存在分歧，不等同于全部一致 |

样本记录生成事实、可选基线构建结果、有效结果数、计划数和毫秒耗时。
启用等价变换后，完整比较与有效结果数覆盖三份程序，基线接受与内部生成检查仍针对原程序。
单样本计时覆盖生成、存证、原始执行及可能的归约，至样本记录保存前结束；任务计时从处理
第一个样本前开始，覆盖各样本处理和保存，到最终任务报告及汇总保存前结束。
这些时长使用 Host 单调时钟，不参与候选选择或结果判定，不作为跨机器算法比较结论。

命令结果按操作错误 `1`、分歧 `2`、比较未完成 `3`、全部一致 `0` 的优先级汇总，
因此保存失败不会掩盖已观察到的分歧，也不会被当作完整成功。
已保存案例继续通过原来的 `replay` 重放；重放不修改批次的旧样本记录或汇总。

## 归约演示

`moon run modules/cli/src/examples/reduction --target native --deny-warn` 使用现有库入口，
对显式种子 7 和 `template-rules-v1` 启用受控输出注入，执行归约、独立确认及源码重放。
演示在 `runs/reduction-demo/` 追加保留原例、候选、确认和重放材料。
它验证检测与归约流程，结果明确标记为注入；实测见
[归约演示记录](../../docs/reduction-demonstration.md)。
