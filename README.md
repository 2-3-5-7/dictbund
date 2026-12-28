# DictBund

把好几本词典放在一起查：网页词典、AI 网页词典、AI API 词典和本地 MDX 词典，一个词一次查完，每本词典一个标签页。

主要用在 Windows 和 Android 上；Linux 能编译，但暂时不打包。

## 核心功能

- **四栏架构**：查词、词典、预设、设置。手机用底栏，电脑用左侧竖栏，只显示图标（名称供读屏使用）。
- **四种词典来源**：
  - **网页词典**：在线查词网站，支持自定义 CSS、规则级实时调试、去广告。
  - **AI 网页词典**：DeepSeek 等网页聊天站，自动填入单词/句子模板并发送。
  - **AI API 词典**：直连 OpenRouter、DeepSeek 或任意 OpenAI 兼容接口，流式 Markdown 渲染、多轮追问、编辑重发、推理强度调节与自定义请求 JSON。
  - **本地词典目录（MDX/MDD）**：原地递归扫描本地文件夹，一键刷新变更，内置索引缓存加速大词典打开。
- **自动预设匹配**：按查询语言、单词/句子类型与设备（电脑/移动端）自动匹配预设；支持启停、复制、拖动调整优先级，空库时支持从备份/同步一键导入。
- **多类型独立并发策略**：
  - 网页词典与 AI 网页词典共享滑动窗口预加载（电脑默认 8 本、手机默认 3 本，可在设置中调整），自动预加载邻近页并释放远端页面；
  - AI API 词典纯原生渲染、极低内存，不受窗口名额限制，预设内全部 AI API 词典均在查词时并行自动请求（命中缓存秒开，请求中在标签旁显示静默状态点）；
  - 本地 MDX 词典不占网页预加载名额，按独立 LRU 保留最近访问的页面（电脑 5 本、手机 3 本，换词清空后台）。
- **快捷查词**：
  - **Windows**：全局快捷键呼出/隐藏查词窗口（默认 `Alt+F1`，可自定义；在词典标签或嵌入式 WebView2 内也能 0 延迟切回输入框全选）、双击 `Ctrl+C` 查词、`Alt + 左键双击` 取词并自动还原剪贴板（快捷查词与桌面端回车查词自动全选输入框便于直接覆盖）；修复了 Windows 剪贴板历史（`Win+V`）在输入框粘贴失效的问题，并记住窗口位置与尺寸。
  - **Android**：选字查词按钮（需在系统无障碍设置里开启，小米手机建议把省电策略设为“无限制”并打开自启动）：在其他应用选中文字后，屏幕侧边出现可拖动的书本按钮，点一下即半屏弹窗查词，只读取选中的文字，不保存屏幕内容；也支持系统选字菜单（`PROCESS_TEXT`）半屏弹窗查词，收紧顶部词典切换标签间距以提升单屏信息密度，历史记录回填不误弹软键盘，自动消除 Android 15 全面屏下嵌入式 WebView 的顶部虚假安全区留白。
- **备份与 GitHub 同步**：支持本地 JSON 导出/导入，以及手动推送/拉取至 GitHub 私有仓库（自动附带 `[PC · 主机名]` / `[Android · 设备名]` 提交标记，无变更自动跳过，显示本机与 GitHub 哪边有改动、改了什么，互相覆盖前先询问并自动备份，默认同步词库并可选附带查词历史与 AI 缓存，支持还原任意历史提交，**绝不上传 API 密钥**）。
- **轻量滚动日志**：自动记录启动耗时、未捕获异常、慢帧、同步与 AI 请求结果到本机应用数据目录的 `dictbund.log`（自动轮转，不记录密钥与 Token）。

Linux 版暂时不能在应用内打开网页词典（Ubuntu 缺少 WPE WebKit 包），会显示网址以便在浏览器打开；目前也不提供 Linux 打包。

## 网页词典与远程调试

- **Windows CSS 工作台**：查词后右键左侧网页词典名，或在词典编辑页点「实时预览 CSS」。左侧显示网页，右侧支持「规则排查」与「代码编辑」双视图，修改后无需刷新页面。规则排查自动拆分规则并显示中文注释与当前页 DOM 命中数（`×N`），支持全开、全关、反选、按分组开关与一键跳至代码行；代码编辑支持 `Ctrl+/` 安全注释/取消注释，顶部可临时开关 CSS、去广告或按 `F12` 打开 DevTools。正常查词注入时自动去注释并压缩。
- **WebView 远程调试**：在「设置」中可开启远程调试——Windows 暴露本机 CDP 端口 `127.0.0.1:9222`（重启生效），Android 即时开启 ADB WebView 远程调试（支持 USB / Wi-Fi ADB 与 `chrome://inspect`）。

## AI API 词典

- **服务与密钥隔离**：在「设置 → AI 服务设置」配置平等的三个服务商：**OpenRouter**、**DeepSeek**、**OpenAI 兼容接口**，支持直接拉取模型列表验证连通性。密钥与自定义地址仅保存在当前设备的安全存储中，同步和导出文件绝不包含密钥。
- **词典级模型与推理配置**：在词典编辑页选择服务商后可点击「拉取模型」搜索选择模型，分别配置单词与句子问题模板，支持行内「测试连接」（报错时直接展示服务商返回的详细 HTTP 错误信息）：
  - **分场景推理强度**：「查单词」与「查句子」各自成组配对（提示词 + 独立推理强度），均提供 `默认 / 关闭 / 低 / 中 / 高` 五档快捷按钮，按服务商自动映射（OpenRouter `reasoning.effort`、OpenAI 兼容 `reasoning_effort`、DeepSeek `thinking.type`；`默认` 不传参），例如单词用 `低` 极速响应、句子用 `中` 深度解析。
  - **附加请求参数（JSON，可选）**：支持填入任意 JSON 对象（如 `{"provider": {"sort": "latency"}}` 或 `{"temperature": 0.3}`），实时校验并合并入请求体，优先级高于上方推理强度（同时保护 `model`/`messages`/`stream` 核心字段）。
- **阅读与多轮对话体验**：
  - 使用浅米灰护眼画布（`#FAFBF8`），支持 Markdown 渲染（内置 CJK 标点加粗预处理，修复 `**词性：**动词` 等 CommonMark 边界不加粗问题且不影响代码块与原文复制）、推理阶段 `思考中…` 提示、流式输出期间停留在回复开头不自动抢滚动条、随时停止、继续追问、编辑任意历史消息并重发、复制与重置对话。
  - **独立字号缩放记忆**：PC 默认 `16px`（`2px` 步进），手机默认 `15px`（`1px` 步进）；支持顶栏 `- / 100% / +`（点百分比一键复位），PC 还支持 `Ctrl + 滚轮` 与 `Ctrl + +/-/0`，按设备保存在本机 `settings.json`。
- **智能缓存与历史**：完整多轮对话自动写入本机 LRU 缓存（`api_cache.json`，高频查词优先保留；切换模型、提示词、推理强度或附加 JSON 时自动隔离失效）；所有查词自动记录频次与词形到 `history.json`，支持按最近/高频排序与筛选。

## 本地词典（MDX / MDD）

在「词典 → 添加 → 本地词典目录」选择一个或多个本地文件夹（Windows 与 Android 均直接原地读取，不复制占用双倍空间；Android 会引导授予所有文件访问权限），自动递归扫描 `.mdx` 并关联同名 `.mdd` 资源，可在「本地词典」分区标题栏一键刷新增删与管理目录。

词条支持内嵌样式、词条跳转、MDD 与同目录侧车 CSS/JS/字体、图片与常见音频，脚本运行在严格断网、禁文件访问的 CSP 沙箱中（`connect-src 'none'`），既支持词典自带的美化排版与折叠展开交互，又绝不联网或读取硬盘文件；本地词典采用独立的最近使用释放策略（手机保留最近 3 本、电脑保留最近 5 本，不抢占网页预加载名额，换词时自动释放后台未查看词典）；大词典自动在应用目录生成索引缓存加速打开，可在设置页一键清空。[dict_reader](https://pub.dev/packages/dict_reader) 暂不支持 MDX 3.0、LZO 和加密记录块。

## 预设匹配与词形还原

- **查询类型与语言识别**：去掉首尾空白后，含内部空白按句子处理，否则按单词处理。本机离线结合 Simplemma 德英词表与 [wordfreq 3.1.1](https://pypi.org/project/wordfreq/3.1.1/) 词频（`assets/languages.json.gz`，CC BY-SA 4.0）估计语言，按预设列表从上到下的优先级自动匹配。
- **词形还原**：查词页默认开启词形还原（如 `Häusern → Haus`、`went → go`），输入框保留原词，点击框内「还原 / 原词」切换按钮可按原词重查。短语与句子保留原文。数据取自 Simplemma 2.0.0（见 `assets/lemmas/NOTICE.txt`），可用 `python tool/build_lemmas.py <Simplemma源码目录> de en` 重建索引。

## 构建与签名

需要 Flutter 3.50.3。

```bash
flutter pub get
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
flutter build apk --release --target-platform android-arm64  # Android
flutter build windows --release                              # Windows
flutter build linux                                          # Linux
```

- **本地签名打包 Android 并安装**：支持通过 `tool/build_android.ps1` 一键打出正式签名 ARM64 Release APK 并 `adb install -r` 覆盖安装，配置说明见 [docs/signing.md](docs/signing.md)。
- **CI 自动打包**：每次推送，GitHub Actions 会并行运行检查并打出 Android（ARM64 正式签名）和 Windows 测试包（`dictbund-<平台>-run<编号>`）。
- **图标**：原图在 `branding/`，重新生成图标见 [branding/README.md](branding/README.md)。

## 致谢

- 思路来自浏览器扩展 Dictionariez（只借鉴想法，没有复用其代码）。
- 网页词典配置格式参考自 Ciyue（词悦）分支；MDX 解析使用 [Ciyue](https://github.com/mumu-lhl/Ciyue) 作者的 [dict_reader](https://pub.dev/packages/dict_reader)（MIT）。AI 客户端与多轮会话由 DictBund 独立实现。

本项目代码使用 MIT 许可。
