# MoonSmith Spore

`zrr1999/moonsmith-spore` 是用 MoonBit 实现的纯语言适配器。它不运行编译器，也不依赖 Spore 安装。

`Expr::check` 在空作用域内推导类型，只有结果为 `Int` 或 `Bool` 的闭合表达式才产生 `Program`。
整数不限机器字长；加、减、乘、小于和相等只取整数操作数。分支要求布尔条件和同型结果。
`Let` 的非负编号在初始化之后才可见；同名绑定可以遮蔽外层。带参数类型的单参 `Lambda`
可捕获外层名字，作为参数传递或返回，也可以绑定为局部非递归函数。没有递归定义、外部输入或效果。

`Program::emit` 产生只含 `main` 的单文件程序。`Ty::protocol` 与 `parse_protocol` 标识
`spore-int-line-v1` 和 `spore-bool-line-v1`。`Ty::normalize_output` 只接受 LF 结尾的
单行规范十进制整数或小写布尔值；不去空白、不截断，也不用另一个后端补值。

开发观察器使用 `spore-main-int-jsonl-v1` 或 `spore-main-bool-jsonl-v1`。`request` 只发送
源码、动态阶段和绑定 `main`，不包含预期结果。`Ty::reply` 要求一行 LF 结尾、无重复键的 JSON；
只有通过解析与检查、绑定类型匹配、没有求值错误或未覆盖绑定且值符合对应标量格式时才返回
`Value`。`Unsupported`、`GraphLimit`、`StepLimit`、`Rejected`、`EvaluationError`、`Invalid`
分别表示未覆盖、图或步数超限、前端拒绝、其他求值错误和无效响应，均不能参与值比较。

## 确定性生成

`synthesize(seed, max_nodes~, generator~)` 返回检查过的程序和 `GenerationRecord`。
两种生成器都将有符号种子的低四字节按小端序放入补零的 32 字节随机流种子，每个程序独立构造一次。
每个 `Expr` 计一个节点，叶子深度为 0，不计类型注解和输出时的语法展开。

默认 `ScalarV1`（`spore-scalar-v1`）使用 1–96 个节点的预算。小预算直接生成整数表达式；
从 16 个节点起还会组合捕获后遮蔽、重复调用、函数参数、柯里化调用与布尔入口。
填充子表达式时按目标类型、可见绑定与剩余节点选择构造，生成后再次从空作用域检查。
生成失败不换种子重试。程序节点预算不代表编译器或解释器的资源上限。

`GuardsV1`（`spore-guards-v1`）使用 4–96 个节点，根节点为 `DivOr`。三个子表达式依次是
被除数、除数和零除数时的返回值，都必须是 `Int`。被除数还可嵌套 `DivOr`。生成除数时有四分之一的
概率直接选零，其余情况按预算构造整数表达式，也可能得到零。

输出时用单参函数绑定除数，让其在检查函数体时保持为参数。通过 `if 0 = d` 的失败分支、
具名 `if h:`、带 `let` 的元组条件或 `match` 臂的 `when` 守卫提供同一除数的非零证据。
只有非零路径才执行 `/` 或 `%`。按 [D-lit](https://github.com/spore-lang/spore-spec/blob/3f82c52d5767bb104bc9d51f4a4e14666afd0b69/spec/semantics.md#d-lit)，
即使除数为负，余数仍非负。模型不提供无守卫的除法，也不推断任意用户源码的精化证明。

## 归约候选

`Program::candidates` 删除无关绑定、简化分支、调用、闭包体和整数。`DivOr` 可整体替换为任一
子表达式，也可保留守卫逐个简化操作数或零分支。按稳定顺序返回
重新检查后仍然闭合、入口类型不变且成本下降的程序。`spore-nodes-magnitude-bits-bytes-v1`
依次比较表达式节点数、整数常量绝对值的位数之和（零为 0 位）和源码字节数。
`integer_magnitude` 记录位数，不把常量本身转成机器整数。简化不保证等价或全局最小；
只有重新执行才能判断是否保留选中的失败。

内部检查只覆盖这个生成子集，不代替 [Spore 规范](https://github.com/spore-lang/spore-spec)或实际编译检查。
