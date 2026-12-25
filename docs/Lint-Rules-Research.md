# Lint 研究报告：每修一个 bug，加一条规则

版本 2（2026-12-25）。数据来自 `master` 的 `5d00991`。规则原型和独立复核已完成。第一批规则正在 [PR 104](https://github.com/ChenYilong/CYLDeallocBlockExecutor/pull/104) 里实现。

## 结论

1. **能做，但只覆盖一部分 bug。** 2026-11-20 以来的 113 个修复提交中，能写成单文件规则的有 15 个（13%），能用守卫脚本检查一致性的有 13 个（12%），只有测试能发现的有 64 个（57%，没有找到能写成规则的形式，大多需要测试），其他（文档、示例、外部服务）21 个。15 个里有 4 个只是清理 SonarCloud 已报的问题，3 个已有测试拦住。分类是一个阅读者的判断，可写规则的比例按 25% 到 31% 理解。所以默认仍是"每个 bug 加一个测试"，能写规则时再加规则。
2. **不要把自定义规则放进 SonarCloud。** 现在用的是自动分析（Automatic Analysis），它不能导入外部 lint 报告；SonarCloud 的文档里也没有找到自定义规则的功能。
3. **规则放在仓库里，在 CI 的 ubuntu 任务里跑。** 建议用 ast-grep 写规则，一致性问题写 `Tests/check-*.sh`。SonarCloud 保持现状。

## 规则能保证什么，不能保证什么

规则拦住的是"同一目录里出现同样的写法"，不是"类似问题不会再发生"。复核时用故意刁钻的写法重写同一个错误：

| 规则 | 漏掉的写法 |
| :-- | :-- |
| Swift 持锁释放 | 21 种中漏 16 种（其中 7 种运行起来确实会卡死） |
| Kotlin `WeakHashMap` | 17 种中漏 13 种 |
| Bash `grep -q` 管道 | 14 种中漏 12 种 |

这些不是日常代码的漏报率，但说明：绿色的 lint 任务不代表锁内代码安全，卡死测试仍是主要保护。只含第一次修复涉及的集合名时，锁规则找不到另外 9 处；要先写宽规则、读完全库的每个命中，再收窄。

## SonarCloud 现状与限制

| 问题 | 答案（来自官方文档） |
| :-- | :-- |
| 自动分析能导入 SwiftLint、detekt、ESLint、SARIF 吗 | 不能："Import of external rule engine reports is not supported." |
| 能加自定义规则吗 | 在读过的页面里没有找到；外部工具的规则不能在 SonarCloud 里启用或关闭 |
| 改成 CI 分析需要什么 | 关掉自动分析（两者不能同时开）、配置 `SONAR_TOKEN`、加工作流步骤；来自 fork 的 PR 拿不到 secret，需要额外处理 |
| CI 分析导入的问题算进质量门吗 | 算，并可在界面上处理 |

文档：[Automatic analysis](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/automatic-analysis.md)、[External analyzer reports](https://docs.sonarsource.com/sonarqube-cloud/analyzing-source-code/importing-external-issues/external-analyzer-reports.md)

如果以后希望规则结果也出现在 SonarCloud 面板上，再切换到 CI 分析并用 SARIF 导入。现在不建议，收益小于维护成本。

## Gitar 如何配合

Gitar 做 AI 审查，不能替代确定性的 lint 规则。

| 能力 | 情况 | 套餐 |
| :-- | :-- | :-- |
| 用自然语言写审查指引：`.gitar/review/*.md` | 可以 | 文档没有写明审查指引本身要哪个套餐；配置仓库、规则和 skills 标为 Pro |
| 仓库规则和自动化：`.gitar/rules/*.md` | 可以评论、打标签、指定审查人，不能让检查失败 | Pro |
| 按发现的严重程度阻止合并 | 可以，需在设置里开启，并配合分支保护 | Pro |
| 读取 GitHub Actions 日志（包括 lint 报错） | 可以，无需配置 | 文档说无需配置 |
| 自动修复 CI 失败 | 可以，`gitar auto-apply:on` | Pro |
| 从 PR 评论中学习 | 可以 | Enterprise |
| 自动生成 lint 规则 | 没有找到 | - |
| 直接读取 SonarQube 结果 | 没有找到 | - |

- `Gitar` 这个检查只要处理完就通过，即使它提出了问题。所以硬性门槛必须是自己的 lint 任务。
- 公开仓库可以申请 "Free for Open Source"（审核通过后包含 Pro 功能）。你现在的账户是哪个套餐，我查不到。
- 现状：PR 101、102、103 上 Gitar 都给了 "Approved"，并写着 "No rules evaluated"。

配合方式，发现一个 bug 时：
1. 先写失败的测试。
2. 错误有固定写法时，加一条 ast-grep 规则；CI 负责拦截，Gitar 从日志里读到失败原因。
3. 无法写成规则的经验（顺序、时序、生命周期），写一段到 `.gitar/review/ios-lifecycle.md`，让 Gitar 审查时注意。这只是提醒，不拦截。

文档：[Rules](https://docs.gitar.ai/features/rules.md)、[Block merge](https://docs.gitar.ai/features/code-review/block-merge.md)、[CI failure analysis](https://docs.gitar.ai/features/ci-failure-analysis.md)、[Plans](https://docs.gitar.ai/account-billing/plans.md)

## 第一批规则（按价值排序）

| 规则 | 来自的 bug | 今天 `master` 的命中 | 方式 |
| :-- | :-- | :-- | :-- |
| 持锁时移除回调，回调在锁内被释放（会永远卡死） | `9c5dc7e`、`7585579` | 0（在修复前的提交上报 16 和 9 处） | ast-grep |
| 释放过程中对 owner 用 `takeUnretainedValue()` | PR 101 的崩溃修复 | 4 处真实命中 | ast-grep，只查库目录 |
| Kotlin `WeakHashMap<Any, …>` 按 `equals` 比较 | `a2e12f3` | `AndroidBinding.kt` 2 处，尚未修 | ast-grep |
| 升版本后仍有安装说明写旧版本号 | 5 个版本脚本修复 | 升版本后剩 10 行 | 守卫脚本 |
| shellcheck 固定 0.12.0，并检查全部 `.sh` | `338c88b` | 1 处；22 个脚本里有 8 个没检查 | 固定版本 |

锁规则的意义：第一次修复时写一条宽规则并扫全库，另外 9 处当晚就能发现。

不建议写规则：`objc_setAssociatedObject`（单看一个文件无法判断对象是否在释放中）、空闭包（SonarCloud 已报）、Mini Program 语法（已有测试）。

## 落地步骤

1. 加 `lint/rules/`、`lint/tests/`（每条规则一个应报和一个不应报的样例）和 `Tests/check-lint.sh`。
2. 固定 ast-grep 版本并校验下载文件；每次运行也校验缓存里的可执行文件。下载命令要限制为 HTTPS（包括重定向），否则 SonarCloud 的 `shell:S6506` 会让质量门失败。
3. 在 `ci.yml` 的 ubuntu `shellcheck` 任务里加一步，同一提交里改 `Tests/run-local-ci.sh`。
4. 例外写在代码行上并注明原因。每条规则要求 `severity: error`，且 `files:` 至少匹配一个文件，否则规则会静默失效。
   每条规则的反例样本直接用修复前的代码。
5. 约定：修 bug 的 PR 写明"测试在哪里；有没有规则，没有的原因"。

## 现状：PR 104

- 已按本报告实现前几条规则，lint 任务在 ubuntu-latest 上通过过一次（13 秒）。
- 复核时发现的问题（当时的提交 `0787a0b`）：SonarCloud 质量门未通过（下载脚本）；Kotlin 规则看不到原始的 `WeakHashMap()` 写法；`takeUnretainedValue` 的例外注明"PR 101 修复"，但当时的 PR 101 仍有这些命中。已交给实现者处理。

## 工具选择

项目自己的规则统一用 ast-grep（固定 0.51.4）：一种规则格式覆盖 Swift、Kotlin、Dart、TypeScript、JavaScript、Bash，单个可执行文件，扫描约 0.2 秒。PowerShell 不支持，用守卫脚本。Semgrep 是备选（需要 Python，慢很多）。现在不引入 SwiftLint、detekt、ktlint、ESLint：默认规则会带来大量告警。

## 还没验证

- 原型运行脚本没有在 Linux 上跑过（PR 104 的脚本跑过）。
- 通用 linter 的告警数量只测过一次，没有复核。
- 日常开发中的误报率没有测量。
