# MoonSmith Spore

`zrr1999/moonsmith-spore` 是用 MoonBit 实现的纯语言适配器。它不运行编译器，也不依赖 Spore 安装。

`Expr::check` 在空作用域内推导类型，只有结果为 `Int` 或 `Bool` 的闭合表达式才产生 `Program`。
整数不限机器字长；加、减、乘、小于和相等只取整数操作数。分支要求布尔条件和同型结果。
`Let` 的非负编号在初始化之后才可见；同名绑定可以遮蔽外层。带参数类型的单参 `Lambda`
可捕获外层名字，作为参数传递或返回，也可以绑定为局部非递归函数。没有递归定义、外部输入或效果。

`Program::emit` 产生只含 `main` 的单文件程序。`Ty::protocol` 与 `parse_protocol` 标识
`spore-int-line-v1` 和 `spore-bool-line-v1`。`Ty::normalize_output` 只接受 LF 结尾的
单行规范十进制整数或小写布尔值；不去空白、不截断，也不用另一个后端补值。

## 确定性生成

`synthesize(seed, max_nodes~)` 返回检查过的程序和 `GenerationRecord`。`spore-scalar-v1`
将有符号种子的低四字节按小端序放入补零的 32 字节随机流种子。每个程序独立构造一次，
节点预算为 1–96，叶子深度为 0。每个表达式计一个节点，类型注解不计。小预算直接生成整数表达式；
从 16 个节点起还会组合捕获后遮蔽、重复调用、函数参数、柯里化调用与布尔入口。
填充子表达式时按目标类型、可见绑定与剩余节点选择构造，生成后再次从空作用域检查。
生成失败不换种子重试。程序节点预算不代表编译器或解释器的资源上限。

内部检查只覆盖这个生成子集，不代替 [Spore 规范](https://github.com/spore-lang/spore-spec)或实际编译检查。
