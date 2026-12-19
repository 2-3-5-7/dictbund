# 进度

最后更新：2026-12-19 中午（北京时间）

## 已完成

- 第一步骨架：四个页面（查词 / 词典 / 预设 / 设置），手机底栏、电脑左侧竖栏，都带文字。
- 数据：一个 library.json（词典和预设）加 settings.json，整份写入再替换。
- 内置词典一键添加（德语查词、德语查句、英德查词三个预设），空页面里就是大按钮。
- 网页词典和 AI 网页：自定义 CSS、去广告、AI 网页自动填问题；从 Dictionariez 导入。
- 预设：选词典和顺序，可按单词 / 句子和学习语言自动切换。
- 风格：奶油底、赤陶主色、金色细线、暖炭灰深色模式；装饰用 Zack 提供的星芒图（`branding/ornament-flower.png` → `assets/ornament.png`），只在空页面、侧栏标题和关于页出现。
- 图标、启动画面、窗口标题都是 DictBund；原图在 `branding/`。
- 自动打包：检查、安卓（只打 64 位 ARM）、Windows 同时开跑；新推送会取消旧的；缓存 Gradle 和 Windows 编译结果。Linux 不再打包（代码仍能编译，应用里网页词典显示网址）。
- 安卓签名：读仓库 Actions Secrets 里的 `ANDROID_KEYSTORE_BASE64`、`ANDROID_KEYSTORE_PASSWORD`、`ANDROID_KEY_ALIAS`、`ANDROID_KEY_PASSWORD`（.jks 或 .p12 都行）；没填就用每次不同的调试签名。

## 待做

- Zack 已填好 4 个 Secrets（2026-12-19）；确认安卓包能覆盖安装。说明见 signing.md。
- 实机测试第一步，收集要改的地方。
- 三个待答的问题：划词查词（安卓分享菜单 / 电脑热键）、生词本和 Anki、发音。
- 第二步：AI 接口；第三步：本地 MDX 词典（用词悦的 dict_reader，MIT）；之后：备份和同步。
