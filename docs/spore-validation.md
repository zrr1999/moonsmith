# Spore 差分与归约验收

2026-12-23，MoonSmith 为 Spore 生成了 10,000 份不同的纯计算程序。公开 Alpha 的原生和 Rust 解释路径
首轮有 9,962 例完整一致。同一批里的前 1,250 份源码另交给三个开发观察器，首轮有 1,248 例完整一致。
两组都没有观察到有效输出分歧。随后[单独检查静态语义](#静态语义与等价写法)，在规范案例之外发现两类可重放的前端推断疑点。
[组合式生成器](#组合式证据生成)在新的上下文里再次触发了这两类异常，还找到了本应被拒绝的零除数调用。

## 首轮结果

| 指标 | 公开 CLI 双后端 | 三个开发观察器 |
| --- | --- | --- |
| 计划种子 | 0–9,999 | 0–1,249 |
| 内部合法 / 计划 | 10,000 / 10,000 | 1,250 / 1,250 |
| Int / Bool 入口 | 7,971 / 2,029 | 961 / 289 |
| 基线原生构建接受 | 10,000 / 10,000 | 不单列构建阶段 |
| 完整比较 / 计划 | 9,962 / 10,000（99.62%） | 1,248 / 1,250（99.84%） |
| 一致 / 有效分歧 / 未完成 | 9,962 / 0 / 38 | 1,248 / 0 / 2 |

内部合法指生成后从空作用域检查通过。基线接受只看 `spore build` 退出码；10,000 次 `check` 也均成功。
完整比较要求每个选中配置都有符合协议的结果。双后端的完整样本中，6,447 个结果超出有符号 64 位，
最大绝对值占 4,227 位。三方首轮共取得 3,748 个有效值，不支持、图超限、步数耗尽、前端拒绝、
求值错误和无效响应均为 0。两组重叠种子的源码逐字节相同，所有可用标量一致，其中 1,244 例两组都完整。

两组均按计划种子计数，不剔除超时，不把重放、固定参考或注入加入分母。预算为每个构建或检查 30 秒、
每次执行 2 秒，每条输出流 65,536 字节。双后端分 8 批，每批 1,250 例；三方分 2 批，每批 625 例。
批内串行，批间并行，两组运行时间重叠。双后端 8 批均返回 3，三方两批依次返回 0、3。

### 超时与重放

双后端的 38 例均在执行原生成品时超时，Rust 解释正常。种子如下：

```text
1096 1194 1206 1207 2345 2346 2437 2450 2451 3602 3603 3692 3704
3705 4850 4851 4935 4948 4949 6102 6201 6213 6214 7349 7350 7444
7457 7458 8598 8599 8689 8700 8701 9844 9845 9925 9937 9938
```

三方种子 1022 的 `observe` 超时，另两方返回 `true`；1054 的 `observe_native` 超时，另两方返回 `-512`。
这两例都不是自举未覆盖。按原预算逐一重放上述 40 份尝试，全部完整一致，原尝试的文件内容不变。
重放没有复现超时，不能据此确定首次超时的原因。

## 不同证据回答不同问题

- **独立预期**：[10 个固定案例](https://github.com/zrr1999/moonsmith/tree/main/cases/spore)覆盖宽整数、比较、分支、遮蔽、闭包捕获、高阶和重复调用。三方首轮 10/10 匹配。双后端首次 8/10，`block-condition` 和 `function-branch` 的原生执行超时；单独重放得到预期的 `17` 和 `false`，随后独立整批检查 10/10 匹配。另有 128 份独立 Python 参考程序，两条公开路径的 256 份 `main` 输出均与预期逐字节相同。这批外部输入不随仓库分发，也不计入固定回归或规模目标。
- **自举边界**：另测局部字符串、44 个 `1` 连加、将 `twice(f)(x) = f(f(x))` 嵌套十层后让自增函数作用于 `0`。原生和 Rust 分别得到 `42`、`44`、`1024`，自举分别报告 `Unsupported`、`GraphLimit`、`StepLimit`。语法错误与类型错误各一例，三方均拒绝。五例均为 `Incomplete`，不是一致或输出分歧。
- **受控归约**：种子 0、节点上限 48、候选上限 16，只替换 Rust 解释的有效观察，不改原始输出。两种模式各接受 2 个候选，成本均从 43 节点、整数常量合计 1,183 位、629 字节降至 1 节点、0 位、23 字节。独立确认和再次重放均保留原配置对：`spore-native` 与 `spore-interp-rust`，或 `observe_native` 与 `observe`。最终各方实际值都是 `0`，替代值为 `1`。这是归约验证，不是编译器缺陷。
- **MoonBit 回归**：同一工作区安装的 `moonsmith` 在仓库外执行种子 42 的五配置任务，移动案例后重放，两次均为 5/5 一致。另用 `0.10.14+7d59c7ec9` 验证历史种子 1272、3745、6968 的构建异常，均完成归约、确认和重放，比较仍为 `Incomplete`。这不是重新执行 [MoonBit 万例实验](acceptance-validation.md)。

## 环境与输入标识

宿主为 Apple M5 Pro、macOS 27.3 arm64。MoonBit 与 core 为 `0.10.18+6c83a7f62`，Moon 为
`0.1.20261028`（`e1e1f15`）。规模比较与注入使用 [MoonSmith 4a36947](https://github.com/zrr1999/moonsmith/commit/4a36947cf79167527fab68352204abbf8895011b)
的 native 实验入口；固定参考使用随后新增的 `regress`。生成器 `spore-scalar-v1` 每个种子构造一次，
最多 48 节点、深度 47。源码摘要按种子升序直接拼接 `original.sp` 的原始字节，不加分隔符。

| 对象 | SHA-256 |
| --- | --- |
| 规模实验入口 | `3c94b85590eb01b718c8015ea0ecce8e7e38cf1a2828e79d4d1be2e14f9962ee` |
| 双后端 10,000 份源码 | `250c99d20c98b6fa7a2319274330466c8535461b3da384596470250aa729a356` |
| 三方 1,250 份源码 | `086ddd903763f02dca8fd843f63d63d43a1ad7f770785c144438c23659977c02` |
| `spore-0.0.1-alpha.2-aarch64-apple-darwin.tar.gz` | `1d6b89f970fa12d558484a61498dace58f518452c1f4c519396d501dd3193e38` |
| 归档内 `bin/spore` | `0090813e174d70a1694433b6c10c46919978149a65f4d40183ceb3c81ee0e011` |
| `observe_native` | `5fb113d8953e8f55936f9a1cea460aee1d1971f0ff231e3192d49bf7eae12e27` |
| `observe` | `e4988cb00754666754cf57805d4723214627baede7420f4fcc85b10dc5835f1c` |
| `observe_spore` | `8802b802af0266fd857df75d224d54b64682104ec5b6784ebdd2ad107c484a10` |

[公开发行归档](https://github.com/spore-lang/spore/releases/tag/v0.0.1-alpha.2)的 GitHub 构建证明对应提交
`e1be8ba00ac11104ada6e19a05eb5ae4db8ef24b`。三方来自另一个[固定提交](https://github.com/spore-lang/spore/tree/8f91632b31f52177127ea886b3f86be9fd4c918d)，
用 Rust/Cargo 1.95.0 构建。自举解释器不是发行版 CLI 的一种模式。调用者声明的提交号和实际二进制摘要分别保存，
声明本身不能证明来源。两种目标都不是 MoonSmith 构建或安装依赖。

## 复查方法

在 MoonSmith 工作区设置 `SPORE` 为可信发行版的绝对路径，`SPORE_SRC` 为上述开发提交的干净源码目录。
使用 Bash、jq 和默认 Cargo 输出目录。只做双后端检查时不需要 Rust 或开发源码。

```bash
SPORE="$SPORE" mise run test-spore
out=$(mktemp -d "$PWD/runs/acceptance-XXXXXXXX")
rev=8f91632b31f52177127ea886b3f86be9fd4c918d
(cd "$SPORE_SRC" && cargo build --release --locked -p sporec-driver \
  --example observe_native --example observe --example observe_spore)
observers=(observers "$SPORE_SRC/target/release/examples" "$rev")
moon build modules/cli/src/examples/spore --target native --deny-warn --output-json > "$out/build.jsonl"
tool=$(jq -er 'select(.package == "zrr1999/moonsmith/examples/spore") | .path' "$out/build.jsonl")
"$tool" "${observers[@]}" regress cases/spore "$out/fixed" > "$out/fixed.jsonl"
```

`mise run test-spore` 按公开 Alpha.2 的规则运行，显式选择 `spore-guards-v1` 和 `spore-evidence-v2`。
它检查两组动态固定预期、标量种子 0–7、守卫种子 0–11、原例重放、受控注入、归约与确认材料重放。
静态检查另跑四个手写对照、16 个生成组和一组应拒绝程序的重放。种子 −115 至 −107、−84 至 −79 和 91
覆盖局部绑定、空消去、擦除转发、商和余数五种用途。这些是公开 Alpha 上应全部匹配的日常对照，不是下文的探索批次。
[Linux 测试工作流](https://github.com/zrr1999/moonsmith/blob/main/.github/workflows/ci-tests.yml)按已核对发行证明的
SHA-256 固定同版本的 Linux x86_64 musl 归档，只运行这组小规模检查。完整样本可按以下方式串行复查；
并行度会影响超时，不能预设与首轮相同的超时种子。

```bash
dual=0 triple=0
"$tool" "$SPORE" sample 0 10000 48 "$out/dual" > "$out/dual.jsonl" || dual=$?
"$tool" "${observers[@]}" sample 0 1250 48 "$out/triple" > "$out/triple.jsonl" || triple=$?
printf 'dual=%d triple=%d\n' "$dual" "$triple"
for batch in dual triple; do
  jq -s 'group_by(.comparison) | map({comparison: .[0].comparison, count: length})' "$out/$batch.jsonl"
done
first=$(jq -sr '.[0].attempt' "$out/triple.jsonl")
"$tool" "${observers[@]}" replay "$first"
```

按批次分别保留退出码：0 为全部一致，2 为存在分歧，3 为存在未完成且无分歧，1 为操作错误。
用每行 `case` 和 `attempt` 分别定位 `case.json` 和 `attempt.json`；核对种子不重不漏、生成预算、
原例与尝试源码、协议、配置及每个进程状态。三方另核对无答案的请求和 `observer.json` 的原始分类。
不能仅以 JSONL 行数或批次退出码推算完整率。将 `first` 替换为目标尝试目录即可单独重放；
归约和注入的参数及记录格式见 [CLI 实验入口](https://github.com/zrr1999/moonsmith/blob/main/modules/cli/README.md#spore-实验入口)。

## 补充实验：模式、条件证据与商余运算

2026-12-23，按 [spore-spec 3f82c52](https://github.com/spore-lang/spore-spec/tree/3f82c52d5767bb104bc9d51f4a4e14666afd0b69/spec/conformance)
的 `spore-conform list --json` 清单选取语言构造。1,261 例中，593 例检查语法接受、拒绝或结构对，
600 例检查静态合法性，68 例指定 238 个动态绑定，没有一个指定 `main`。语法接受不表示类型合法，
静态拒绝也不是运行失败。这里只参考规则，另写纯计算入口，不把参考的案例数算作 MoonSmith 的覆盖数。

`spore-guards-v1` 在上述宿主和被测二进制上单独运行，不改变标量万例实验的分母。
四种写法分别通过零字面量模式、具名条件、元组条件绑定或 `match` 守卫引入非零证据。
下表按种子升序对每批原始源码直接拼接取 SHA-256。

| 节点上限 | 种子 | 公开双后端首轮完整一致 | 源码 SHA-256 |
| --- | --- | --- | --- |
| 4 | 0–127 | 128/128 | `1c629b8f229ee1caab3715bab0697d8d91666411cba675f2edf69e0913b8f457` |
| 48 | 0–511 | 512/512 | `a1d4d15ba2fb2fedeaaaa9bcf55b636023934f4457425755522c0daf569d9425` |

另用独立的 Python 求值程序解析这 640 份源码，按词法作用域求值，条件只执行选中分支。
除数 `d` 非零时先求 `q, r = divmod(n, abs(d))`，若 `d < 0` 则取反商，余数不变；零时只取备用值。
计入嵌套调用，参考求值走了 214 次零分支、312 次求商和 337 次取余，其中 329 次除数为负。
两条路径的 1,280 个输出均与预期逐字节相同。该辅助程序不随仓库分发。

日常检查除[七个手写参考](https://github.com/zrr1999/moonsmith/tree/main/cases/spore-patterns)（双后端 7/7 匹配）外，
还核对 48 节点预算下四个种子的实际输出，防止两个后端一致执行生成器写错的表达式：
种子 0、6 遇到零除数，分别取 `-3` 和 `-9 × 14 = -126`；种子 7 对 `-9` 取余得 `7`，
再对 `-14` 取余仍为 `7`；种子 11 的负被除数绝对值小于正除数，欧几里得商为 `-1`。

受控注入使用守卫种子 0、48 节点预算和 16 个候选预算，从 25 节点降至 1 节点，独立确认和重放均保留分歧。

48 节点组的前 32 份源码及七个新参考另交给开发观察器。原生与 Rust 的值均符合预期，
自举全部报告 `Unsupported`。三方完整比较为 **0/39**，不是 39 例一致。沿用上文变量复查：

```bash
"$tool" "$SPORE" sample 0 128 4 "$out/small" spore-guards-v1
"$tool" "$SPORE" sample 0 512 48 "$out/guards" spore-guards-v1
"$tool" "$SPORE" regress cases/spore-patterns "$out/patterns"
"$tool" "${observers[@]}" sample 0 32 48 "$out/observer-guards" spore-guards-v1
"$tool" "${observers[@]}" regress cases/spore-patterns "$out/observer-patterns"
```

最后两条在该版本分别返回 3（比较未完成）、1（参考未全部匹配）。

### 具名条件的证据推断候选

检查零除数时还观察到一个与运行结果无关的差异。以下两个程序分别保存为独立文件，使用 `run int` 检查：

```text
fn main() -> Int { if h: false { let e: Empty = h; 9 } else { 7 } }
```

```text
fn main() -> Int { if h: false { let e: Empty = _; 9 } else { 7 } }
```

公开 Alpha 的 `build` 和 `check` 接受显式 `h`，两条执行路径都返回 `7`；换成 `_` 均报告
`missing_evidence`，没有执行值。开发观察器也都拒绝后一例。按保存源码分别重放，结果不变。
按 [S-holes](https://github.com/spore-lang/spore-spec/blob/3f82c52d5767bb104bc9d51f4a4e14666afd0b69/spec/semantics.md#s-holes)
和 [S-condition-evidence](https://github.com/spore-lang/spore-spec/blob/3f82c52d5767bb104bc9d51f4a4e14666afd0b69/spec/semantics.md#s-condition-evidence)，
成功分支有类型归约到 `Empty` 的局部证据 `h`。这两条规则的登记状态均为 `documented`。
此处记录的是前端推断候选，不是后端值分歧，也未把拒绝当作固定回归的正确预期。

## 静态语义与等价写法

2026-12-24，使用上文相同的宿主、公开 Alpha 和开发版 `observe`，只做 `Check`。
每次检查限时 30 秒，stdout 和 stderr 各限 65,536 字节。
本次 native 实验入口 SHA-256 为 `ec5c5a7238f09458dc7645cd22543d27f95677bd278e08d913bbd78e20cc6999`。
两个目标来自不同提交，但沿用同一前端实现。独立预期来自规范或按规则构造的对照，不能用两者一致代替。

### 规范案例

输入为 [spore-spec 3f82c52 的静态目录](https://github.com/spore-lang/spore-spec/tree/3f82c52d5767bb104bc9d51f4a4e14666afd0b69/spec/conformance/cases/static)。
按 `spore-conform list --json` 逐例核对了 ID、源码摘要、接受性、上下文和绑定清单，类型预期取自同名 TOML。
162 例应接受，438 例应拒绝；7 个接受例还要求精确匹配 15 个绑定类型，5 个拒绝例指定了模块身份。

| 显式选择 | 公开 CLI 有效决定 | 开发观察器有效决定 | 类型匹配 | 完整匹配 | 未完成 |
| --- | --- | --- | --- | --- | --- |
| 仅公开 CLI | 595 | 未选择 | 未提供 | 588/600 | 12 |
| 公开 CLI 与开发观察器 | 595 | 600 | 15/15 | 600/600 | 0 |

公开 CLI 的 162 个接受例中有 8 例带警告。433 个拒绝例的首个诊断码与开发观察器相同，
但判定只比较接受性。另 5 例仅观察器能提供所需模块身份，未替 CLI 补写观察。
600/600 指静态要求，不包括两个 `contract` 选择点、语法结构或动态输出。规范源码不随仓库分发。

### 早期生成对照

`spore-evidence-v1` 从八种预写结构中选择一种，再替换常量、条件和证明表达式。
种子 −32 至 31，每组四种写法，共 256 份不同源码。按种子升序、
组内 `explicit`、`inferred`、`block`、`alias-inferred` 顺序直接拼接源码，SHA-256 为
`02c7e38ac1dfb59b1848926626f4b92103233d0698d6e97c558a7f7c01ab76b4`。
两个目标对同一源码的决定全部一致：各接受 168 份、拒绝 88 份。拒绝中 64 份符合预期，
另 24 份按规则应接受。64 组证据均完整，**48 组符合预期，16 组出现以下两类异常**。

| 代表种子 | `h` | `_` | `{ h }` | `{ let copy = h; _ }` | 受影响组数 |
| --- | --- | --- | --- | --- | --- |
| 7：具名条件，目标为 `Empty` | 接受 | `missing_evidence` | 接受 | 接受 | 8 |
| 6：守卫后的非零证据 | 接受 | 接受 | `ambiguous_evidence` | `ambiguous_evidence` | 8 |

这两类按规则均预期接受。种子 7 的前两份源码与上文 `Empty` 对照逐字节相同。
种子 6 在 `match` 守卫中绑定证据，后面的取余要求检查同一除数非零。另行缩小后，无需 `match` 或取余即可复现：

```text
fn f(d: Int) -> Int {
  if Int.is_nonzero(d) {
    let h: when (Int.is_nonzero(d)) = _;
    let e = { h };
    1 / d
  } else { 0 }
}
```

把 `{ h }` 换成 `h` 或 `(h)` 均接受。保留 `{ h }`，在除法前加 `let same: (e ~= h) = refl(h);`，
若末项是 `1` 则接受，若是 `1 / d` 仍在除数处报歧义。反过来，将 `e`、`h` 作为两个独立的同型参数时，
同一反身证明被拒绝。按 [S-eq-refl](https://github.com/spore-lang/spore-spec/blob/3f82c52d5767bb104bc9d51f4a4e14666afd0b69/spec/semantics.md#s-eq-refl)
与 `S-condition-evidence`，同级候选应按定义相等合并。这里没有假设任意同类型证明都相等。

16 个有发现的组分别追加重放两次，32 次均保留全部决定和判定，原始文件内容未变。
四个仓库静态对照均符合预期。另用错误的类型预期确认 `signature` 能独立报告违反，
用语法错误确认即使预期拒绝也只会得到 `Inconclusive`。这些对照与重放均不计入首轮。
没有修改编译器、确认根因或将静态发现交给动态归约器。

### 静态复查

沿用上文 `tool`、`out`、`SPORE`、`SPORE_SRC` 和 `rev`，将 `SPEC` 指向上述固定的规范源码目录。
只有重新生成 v1 需要 `v1_tool`：在 [MoonSmith da20afc](https://github.com/zrr1999/moonsmith/tree/da20afca061034d2abf7038e5f7127c108a5cdf0)
上用相同的 `moon build` 命令构建旧入口。已有案例直接用当前入口重放。
仅 CLI 的规范批次返回 3，增加观察器返回 0，生成批次及示例重放在这两个版本上返回 2。

```bash
static="$SPEC/spec/conformance/cases/static"
paired=("$SPORE" static with-observer "$SPORE_SRC/target/release/examples/observe" "$rev")
"$tool" "$SPORE" static cases "$static" "$out/cli" > "$out/cli.jsonl" || test "$?" = 3
"$tool" "${paired[@]}" cases "$static" "$out/both" > "$out/both.jsonl"
"$v1_tool" "${paired[@]}" sample -32 64 "$out/evidence" > "$out/evidence.jsonl" || test "$?" = 2
for seed in 6 7; do
  saved=$(jq -er --arg id "spore-evidence-v1/$seed" 'select(.id == $id) | .case' "$out/evidence.jsonl")
  "$tool" "${paired[@]}" replay "$saved" || test "$?" = 2
done
```

逐行核对 `checks`、`complete` 和 `verdict`，从 `attempt.json` 追溯实际进程与诊断。
`Finding` 可与证据不完整同时出现，不以批次退出码推断每组是否完整。

## 组合式证据生成

2026-12-25，用 `spore-evidence-v2` 从空作用域逐步引入证据，在同一使用处生成四种证明表达式。
预期由[证明环境和用途](https://github.com/zrr1999/moonsmith/blob/main/modules/spore/README.md#静态证据对照)推导，
不从固定对照或任何一个目标读取。种子 −256 至 255 共 512 组，373 组应接受，139 组应拒绝。

- 只看引入证据的步骤种类和先后顺序，共 **342 种序列**。保留谓词、参数和别名指向后有 417 条不同的 `shape.path`。
  再区分使用哪份证明、目标类型、用途和闭包位置，得到 473 种 `shape`。这些统计都不计常量和标量子树的变化。
- 2,048 份源码逐字节互异；按上文的种子和组内顺序拼接，SHA-256 为
  `0ac34e08c065b23a7a39cde1fd88c41f5084a67bb60ea3b3f90ca375daffb6f3`。
  两个版本的原始源码与预期逐组相同，实验入口 SHA-256 为
  `d22e4c17f1b03c9247ff169edd7922c7dd727114d7886a91dda5ead281d15376`。

每个版本用同一提交的 `spore check` 和 `observe`，各自执行 2,048 次静态检查。两条路径共享前端，
对每份源码的接受性和拒绝时的首个诊断码均相同，下表按源码计一次。全部组证据完整。

| Spore 提交 | 符合预期的组 | 有发现的组 | 意外拒绝的源码 | 意外接受的源码 |
| --- | --- | --- | --- | --- |
| [8f91632](https://github.com/spore-lang/spore/tree/8f91632b31f52177127ea886b3f86be9fd4c918d) | 323 | 189 | 306 | 38 |
| [04fea4f](https://github.com/spore-lang/spore/tree/04fea4fefab00c715e55407e42bafbe1251b4531) | 512 | 0 | 0 | 0 |

旧版意外拒绝中，288 份报 `ambiguous_evidence`，18 份报 `missing_evidence`。例如种子 3 在守卫中取得
非零证据，进入闭包后用纯块或局部别名包装证明，随后的除法报歧义。种子 −34 在元组成功分支内嵌套
假条件、闭包和匿名非零测试，空匹配前只有直接推断 `Empty` 的写法缺少证据。
另外 13 组共 38 份源码被意外接受，均在已知假条件下用零作除数。按
[S-integer-division](https://github.com/spore-lang/spore-spec/blob/8a6f7d91c935c2d2eb39132f58834dd674066a8d/spec/semantics.md#s-integer-division)，
即使已有 `Empty` 证明也必须拒绝这些调用。

将旧版 189 个有发现的组以及上文全部 64 个 v1 组按保存的源码在修复版上分别重放，253 组均符合预期。
重放不计入首轮。组数不是独立缺陷数，静态检查不验证运行时行为。

### 复查组合与判定

沿用当前 `tool` 和 `out`。令 `SPORE_SRC` 和 `FIXED_SRC` 分别指向上表两份干净的源码目录。
使用 Cargo 1.95.0 的默认 debug 输出目录，保持上文的静态预算。两个开发版本仅作本次对照目标。
首轮旧版返回 2，修复版返回 0。循环结束后，用修复版重放旧版的种子 −34。

```bash
for label in old fixed; do
  src=$SPORE_SRC
  if [ "$label" = fixed ]; then src=$FIXED_SRC; fi
  (cd "$src" && cargo build --locked -p spore --bin spore && \
    cargo build --locked -p sporec-driver --example observe)
  bin=$src/target/debug
  target=("$bin/spore" static with-observer "$bin/examples/observe" "$(git -C "$src" rev-parse HEAD)")
  file="$out/v2-$label.jsonl"
  code=0
  "$tool" "${target[@]}" sample -256 512 "$out/v2-$label" spore-evidence-v2 > "$file" || code=$?
  printf '%s: %d\n' "$label" "$code"
  jq -s '{groups:length, complete:map(select(.complete))|length,
    steps:map(.shape.path|map(if type=="array" then .[0] else . end))|unique|length,
    paths:map(.shape.path)|unique|length, shapes:map(.shape)|unique|length,
    matches:map(select(.verdict=="Match"))|length}' "$file"
done
saved=$(jq -er 'select(.id=="spore-evidence-v2/-34") | .case' "$out/v2-old.jsonl")
"$tool" "${target[@]}" replay "$saved"
```

## 严格元组与有序证据

这是另一组语言规则，不能用上表的预期或旧版 `tuple-shadow` 判定。`spore-evidence-v3` 沿用 v2 的作用域与用途，
但种子 24 的两份证明现在应选首项，种子 30 的矛盾分支可以提供零的非零证明。重新生成和重放要分开：
`static replay` 仍按保存的预期检查原件，不会把旧组改成新规则。

指定同一开发提交的 `DEV_SPORE`、`OBSERVE` 与完整 `COMMIT`，另用空目录存放记录。开发编译器只作被测目标。

```bash
paired=("$DEV_SPORE" static with-observer "$OBSERVE" "$COMMIT")
"$tool" "${paired[@]}" cases cases/spore-uniform/static "$out/uniform-static"
"$tool" "${paired[@]}" sample -256 512 "$out/v3" spore-evidence-v3 > "$out/v3.jsonl"
"$tool" "$DEV_SPORE" regress cases/spore-uniform/patterns "$out/uniform-patterns"
"$tool" "$DEV_SPORE" sample 0 100 48 "$out/strict" spore-guards-v2 > "$out/strict.jsonl"
```

[固定参考](https://github.com/zrr1999/moonsmith/tree/main/cases)另有独立预期。动态 `sample` 只比较两个后端，
即使 `Consistent` 也要另外核对算术结果和执行过的分支。
