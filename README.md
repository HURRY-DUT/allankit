# AllanKit · 频率稳定度分析

Streaming Allan, modified Allan, time and Hadamard deviations in MoonBit. Keep valid windows on both sides of a measurement gap without forming differences across it.

一个时钟在断开前的读数为 `2 2`，重连后为 `6 6`。把四个样本直接拼接，跳变会被算作一次频率波动。输入 `2 2 NA 6 6` 后，AllanKit 只比较各段内部的相邻读数。取平均因子 `m = 1` 时，重叠艾伦偏差为 0，共有 2 个有效项。每段都太短，无法估计阿达玛偏差，表格显示横线。

核心库使用纯 MoonBit，只依赖标准库。可一次分析一组等间隔读数，也可边采集边更新结果。离线网页使用同一个计算核心，适合检查计数器记录、时钟比对数据和仿真序列。

## 运行

安装 [MoonBit 工具链](https://www.moonbitlang.com/download/) 后，在仓库根目录运行以下命令。示例程序输出 NIST 九点数据在两个平均时间下的 JSON 结果。

```sh
moon check --deny-warn
moon test
moon run cmd/main
```

生成离线网页还需要 Node.js。本项目在 moon 0.1.20261207、moonc v1.0.0-rc2 和 Node.js 24 上测试。构建脚本从 `MOON_HOME` 或默认的 `~/.moon` 读取标准库许可文件，无需安装 npm 依赖。

```sh
node web/build.mjs
node web/check.mjs
```

双击生成的 `_build/AllanKit.html` 即可使用。也可以从成功的 GitHub Actions 运行中下载 `AllanKit-offline` 并解压。所有计算在浏览器本地完成，页面不发送观测数据。

1. 选择分数频率或时间偏差，填写采样间隔，单位为秒。
2. 粘贴一列数值。用空格、逗号或换行分隔，用 `NA` 显式标记采集中断。空行只是分隔符。
3. 平均因子留空时，网页选取最长一段内能形成两个完整窗口的 2 的幂。也可填写 `1, 10, 100`。网页自动排序和去重，最多接受 32 个不同因子和 20 万个输入项。
4. 点击「计算稳定度」，在图例中开关曲线。鼠标指向曲线或聚焦后按方向键读数。对数图只画正值，表格和 CSV 保留零值，CSV 对缺测结果留空。

## 在 MoonBit 中调用

在同一模块的调用包中加入依赖。可直接参考 [cmd/main](cmd/main/main.mbt) 的完整示例。

```moonbit
import {
  "HURRY-DUT/allankit",
}
```

下列代码放在允许抛出错误的函数中。第一段用批处理，第二段演示中断后如何继续统计。

```moonbit
let points = @allankit.analyze(
  [892.0, 809.0, 823.0, 798.0, 671.0, 644.0, 883.0, 903.0, 677.0],
  dt=1.0, factors=[1, 2],
)
let oa = points[1].oadev.unwrap()
assert_eq(oa.terms, 6)
assert_true((oa.value - 85.95287).abs() < 0.000005)

let s = @allankit.Stream::new(dt=1.0, factors=[1, 2])
s.push_many([2.0, 2.0])
s.gap()
s.push(6.0)
s.push(6.0)
let p = s.snapshot()[0]
assert_eq(p.oadev.unwrap().value, 0.0)
assert_eq(p.oadev.unwrap().terms, 2)
assert_true(p.hdev is None)
```

- 默认输入是无量纲分数频率 `y = (f − f₀) / f₀`。如果原始读数是 Hz，先用标称频率换算。
- 使用 `input=Phase` 时传入以秒计的时差 `x`。每段首点给出基线，随后按 `yᵢ = (xᵢ₊₁ − xᵢ) / dt` 换算。弧度、以纳秒为单位的时差和绝对时间戳均需先转换。
- `push_many` 可连续调用，分批读入不会断开窗口。`gap()` 丢弃窗口和相位基线，保留各指标的平方和及项数。每段重新对齐，汇总后再开方，因而长短段按有效项数加权。
- `snapshot()` 可重复读取，按调用方给出的因子顺序返回结果。`Some` 包含 `value` 和 `terms`，没有有效窗口时为 `None`。计数代表平方项数，重叠窗口可能相关，不能直接当成独立样本数。

## 计算约定

平均时间为 `τ = m × dt`。令 `dᵢ` 为从位置 i 起相邻两组 m 点分数频率均值之差，`hᵢ = dᵢ₊ₘ − dᵢ`。表中 n 表示每段**分数频率**样本数，输入时差时等于该段时差点数减一。负的项数按 0 计，各段项数相加。

| 指标 | 取样与归一化 | 每段项数 |
| --- | --- | --- |
| ADEV · 艾伦偏差 | 每隔 m 点取 d 的均方根，再除以 √2 | ⌊n/m⌋ − 1 |
| OADEV · 重叠艾伦偏差 | 全部 d 的均方根除以 √2 | n − 2m + 1 |
| MDEV · 修正艾伦偏差 | 对 d 做 m 点滑动平均，再取均方根除以 √2 | n − 3m + 2 |
| TDEV · 时间偏差 | τ × MDEV / √3，单位为秒 | n − 3m + 2 |
| HDEV · 阿达玛偏差 | 每隔 m 点取 h 的均方根，再除以 √6 | ⌊n/m⌋ − 2 |
| OHDEV · 重叠阿达玛偏差 | 全部 h 的均方根除以 √6 | n − 3m + 1 |

[核心实现](allankit.mbt)先求相隔 m 点的差，再对差值求平均，避免在两个带有大偏置的均值之间做减法。[数值模块](numeric.mbt)使用补偿求和，按完整块校正滑动和，并缩放平方和。对 k 个平均因子，每个输入的摊销时间为 O(k)，窗口存储上界为 O(Σm)，缓冲区随实际输入增长。网页另外保留一份待分析的完整数据。

### 适用范围

每段内必须等间隔采样，且所有段的采样间隔相同。程序不会根据时间戳自动识别缺测、插值、移除漂移或推断置信区间。若中断前后已换了被测时钟或测量条件，请分别分析。

库要求 `dt` 有限且为正，因子列表非空，元素是互不重复的正 Int32。`InvalidSample` 会拒绝非有限样本，保留此前已成功写入的数据。整批写入出错时，已写入的前缀仍然有效，除非出现数值范围错误。若遇到 `NumericLimit`，请调整单位或缩短记录并新建流。计算采用双精度浮点，已在输入时丢失的微小差异无法恢复，极小的结果仍可能下溢为零。

## 复核方法

- [标准样例](allankit_test.mbt)对照 W. J. Riley 的 [NIST SP 1065，第 107–109 页，表 29–32](https://nvlpubs.nist.gov/nistpubs/Legacy/SP/nistspecialpublication1065.pdf#page=117)。9 点序列验证 m = 1、2，1,000 点伪随机序列验证 m = 1、10、100。共 30 个偏差值，绝对容差取表中最后一位的半个单位。有效项数另外按窗口定义核对。
- [流式测试](stream_test.mbt)覆盖连续分块、相位重新锁定、不同长度的记录、线性漂移、样本不足、非法配置和极端数量级。
- [独立复算](web/check.mjs)从最终 HTML 读取实际编译的函数，用相位的二阶、三阶差分直接重算 512 组输入的 4,608 行结果，逐项比较偏差、有效项数和缺失值。测试使用固定种子。

## 许可与开发说明

[Apache-2.0](LICENSE) · HURRY-DUT。项目使用 AI 辅助设计、编程、测试和文档编写。NIST 数据用于可复现的数值比对。离线页面附带 MoonBit Core 的许可和致谢。
