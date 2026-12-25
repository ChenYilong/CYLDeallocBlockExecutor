# Lint 研究报告：每修一个 bug，加一条规则

版本 1（2026-12-25）。数据来自 `master` 的 `5d00991`。规则原型和独立复核还没完成，结果之后补充。

## 结论

1. **能做，但只覆盖一部分 bug。** 2026-11-20 以来的 113 个修复提交中，能写成单文件规则的有 15 个（13%），能用守卫脚本检查一致性的有 13 个（12%），只有测试能发现的有 64 个（57%），其他（文档、示例、外部服务）21 个。15 个里有 4 个只是清理 SonarCloud 已报的问题。所以默认仍是"每个 bug 加一个测试"，能写规则时再加规则。
2. **不要把自定义规则放进 SonarCloud。** 现在用的是自动分析（Automatic Analysis），它不能导入外部 lint 报告；SonarCloud 的文档里也没有找到自定义规则的功能。
3. **规则放在仓库里，在 CI 的 ubuntu 任务里跑。** 建议用 ast-grep 写规则，一致性问题写 `Tests/check-*.sh`。SonarCloud 保持现状。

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

锁规则的意义：如果第一次修复时就写了它，另外 9 处当晚就能发现。

不建议写规则：`objc_setAssociatedObject`（单看一个文件无法判断对象是否在释放中）、空闭包（SonarCloud 已报）、Mini Program 语法（已有测试）。

## 落地步骤

1. 加 `lint/rules/`、`lint/tests/`（每条规则一个应报和一个不应报的样例）和 `Tests/check-lint.sh`。
2. 固定 ast-grep 版本并校验下载文件。
3. 在 `ci.yml` 的 ubuntu `shellcheck` 任务里加一步，同一提交里改 `Tests/run-local-ci.sh`。
4. 例外写在代码行上并注明原因。
5. 约定：修 bug 的 PR 写明"测试在哪里；有没有规则，没有的原因"。

## 还没验证

- ast-grep 三条规则和 shellcheck 跑过；其余命中数来自 grep 和阅读。
- 工具来自本机已有的下载目录，来源没有校验。
- 规则的独立复核、CI 步骤实跑、各语言 linter 的比较还没做完。
