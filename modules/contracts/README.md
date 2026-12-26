# MoonSmith Contracts

实现[共享契约](../../fps/FP-0001-workspace-modules.md#term-shared-contracts)，
包含语言无关的命令、进程结果、执行观察、异常指纹、判定、案例和执行记录。

`OracleResult` 以 Oracle、配置和阶段标识一项判断，结果区分满足、违反、不适用和证据不足。
`Assessment` 保存这些结果的不可变快照；完整性要求所提交的结果非空、无重复标识且无证据不足，
不会推断调用方未声明的检查。`FailurePredicate` 为原型的异常类别加上 Oracle 身份，
`PredicateStatus` 区分保持、不保持、不可判定和不适用。更复杂的关系判据由后续 Oracle 扩展。
`Assessment` 用于库内交互，`PredicateStatus` 也用于保存归约确认状态；
现有 `Attempt` 继续保存原型主结论与原始观察。

`Case` 保存原始生成配置与参考结果，`Attempt` 保存一次实际执行的工具链、命令和输出。
记录通过标准库 JSON 编解码；`format_version = 1` 标识参考案例格式。

原始进程输出与可选故障注入输出分别保存。数据结构不包含语言 AST 或宿主资源句柄。

## 差分记录

`Phase` 区分生成成品的 `Build`、只检查输入的 `Check` 和运行的 `Execute`。
穷举匹配的调用方需处理新增的 `Check`。原 MoonBit 记录的阶段和序列化格式不变。

`Comparison` 表达无参考值的差分结果：全部配置一致、两个有效配置结果不同，或比较未完成。
它与已有参考判定 `Verdict` 分开表示，避免改变旧案例结论的含义。

`DifferentialCase` 与 `DifferentialAttempt` 使用 `format_version = 2`，不要求参考值。
案例包含 `GenerationRecord`（种子、生成器版本、有效预算和实际规模）、生成源码与构建文件、
观察协议、计划配置和执行超时；输入嵌入源码，程序无参数且 stdin 为空。
执行记录保存当前工具链和平台探测的 `ProcessEvidence`、各配置的原始观察及 `Comparison`。
版本 2 的重执行使用保存材料，不要求仍能运行当时的生成器，也不转换旧参考结论。

独立源码使用版本 4 的 `SourceCase`，以语言标识、源码、配置、预算和结果协议确定执行输入，
仅在生成时附带 `GenerationRecord`。对应的 `DifferentialAttempt` 也标记为版本 4。
Spore 的单文件案例不包含 MoonBit 构建清单，不改写版本 1、2 或 3 的记录。

`CheckCase` 是版本 5 静态案例的输入：ID、规则、预期接受性、可选绑定类型和模块上下文，
以及一组具名的 `CheckSource`。生成案例可附带由语言适配器定义的 `shape` 结构摘要，供统计组合使用；
缺省不影响检查或重放。静态案例不要求可执行入口。静态尝试分别保存 `Check` 观察、
各项 `OracleResult`、完整性和主结论，不把拒绝或诊断编码为执行值。

`DifferentialReduction` 是独立的版本 3 归约摘要，关联原始尝试、固定配置对、候选预算及计数、
最佳结果和独立确认尝试。`cost_model` 说明成本定义，`original_cost` 与 `best_cost` 保存
`ReductionCost` 的节点数、整数常量量级与源码字节数；顺序及计算语义由语言适配器解释。
节点数直接读取成本记录，不维护另一份副本。记录还明确停止原因、确认状态和操作错误，
`elapsed_ms` 保存搜索及独立确认的单调时钟耗时。
版本 1、2 的旧摘要保持原样；源码重放读取案例和尝试材料，不依赖归约摘要。
摘要升版不改变版本 2 的案例、尝试或原始生成记录，也不表示搜索可以恢复。

`ReductionProgress` 与 `ReductionTrial` 表达运行时搜索摘要和逐候选判定；
`BuildFailureReduction` 关联专用 `FailurePredicate`。构建异常继续使用本地报告，已有差分归约仍保存上述版本 3 格式。
`ReductionProgress` 与 `ReductionTrial` 同时支持 JSON 编解码，供组归约记录保存搜索事实。

`EquivalentComparison` 是应用和报告之间的运行时视图，以程序标签限定观察配置名，
关联各份已保存尝试、总体 `Comparison` 与操作错误；各尝试的原始配置名和观察保持原样。
它本身不提供独立 JSON 编解码；本地报告和组记录关联各份执行材料。

`EquivalentGroupRecord` 使用独立的 `format_version = 1`，保存
[等价程序组](../../fps/FP-0002-moonbit-semantic-contract.md#term-equivalent-program-group)的
成员身份、变换版本、源码、相对尝试路径，以及所属案例原源码、配置计划、观察协议、注入标记和总体比较。
每个 `GroupMember` 关联既有版本 2 尝试；重放前检查材料一致性，不修改原尝试。
`EquivalentGroupReduction` 的版本 1 记录固定的成员与配置对、变换关系和 `ReductionProgress`，
其中原组、候选组、最佳组和确认组均以相对目录关联。记录不提供搜索恢复或通用格式迁移。

## 有限任务记录

版本 2 的 `TaskSample` 关联显式种子与结果：`TaskOutcome` 区分取得比较结果和操作失败。
取得结果时，`TaskObservation` 链接原始案例与尝试，并保留比较结论及可选操作错误。
因此已经观察到分歧但保存失败时，两项事实可以同时记录。启用等价变换时，样本结论
涵盖原程序和变换程序，具体关系由原始尝试旁的本地报告和组记录关联。

样本保留成功构造并完成内部检查的 `GenerationRecord`，生成失败时缺省；后续保存失败
不会把已经完成的内部检查改记为失败。`baseline_build` 区分构建正常退出、未正常退出和没有基线构建观察，
`comparable_results` 与 `planned_results` 保留有效结果数量和计划分母，`elapsed_ms` 记录样本处理耗时。

`TaskSummary` 的 `format_version = 2` 独立于单案例格式，保存任务名、计划与已尝试样本数、
各比较结论、操作错误、内部检查通过、基线构建尝试与接受、全部配置取得有效结果的计数，
以及处理样本至汇总前的单调时钟耗时。操作错误可以与比较结论重叠。
旧任务汇总保持原样，案例源码重放不读取任务汇总。
这些类型只描述事实，不读取 TOML、不调度执行，也不包含具体语言的生成预算类型。
