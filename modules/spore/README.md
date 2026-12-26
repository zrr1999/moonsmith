# MoonSmith Spore

`zrr1999/moonsmith-spore` 是用 MoonBit 实现的纯语言适配器。它不运行编译器，也不依赖 Spore 安装。

`Expr::check` 在空作用域内推导类型，只有结果为 `Int` 或 `Bool` 的闭合表达式才产生 `Program`。
整数不限机器字长；加、减、乘、小于和相等只取整数操作数。分支要求布尔条件和同型结果。
`Let` 的非负编号在初始化之后才可见；同名绑定可以遮蔽外层。带参数类型的单参 `Lambda`
可捕获外层名字，作为参数传递或返回，也可以绑定为局部非递归函数。没有递归定义、外部输入或效果。

`Program::emit` 产生只含 `main` 的单文件程序。`Ty::protocol` 与 `parse_protocol` 标识
`spore-int-line-v1` 和 `spore-bool-line-v1`。`Ty::normalize_output` 只接受 LF 结尾的
单行规范十进制整数或小写布尔值；不去空白、不截断，也不用另一个后端补值。

内部检查只覆盖这个生成子集，不代替 [Spore 规范](https://github.com/spore-lang/spore-spec)或实际编译检查。
