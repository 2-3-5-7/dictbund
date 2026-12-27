# 安卓签名

安卓包用一把固定的签名，装新包可以直接覆盖旧的，词典和设置都留着。

签名文件由 Zack 自己生成（PKCS12，`.p12`），只存在本机和仓库的 Actions Secrets 里，**绝不进入 Git 仓库**（`.gitignore` 已忽略 `android/keystore/`、`android/signing.local.ps1`、`*.p12`、`*.pem`、`*.jks`、`*.keystore`）。

## GitHub Actions 签名（云端打包）

打包时 CI 把 Secrets 解码到临时文件夹，用完就删。

| Secret | 是什么 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | 签名文件（`.p12` 或 `.jks`）整个转成的 base64 文本 |
| `ANDROID_KEYSTORE_PASSWORD` | 签名文件的密码 |
| `ANDROID_KEY_ALIAS` | 文件里那把密钥的名字（别名），现在是 `dictbund` |
| `ANDROID_KEY_PASSWORD` | 密钥本身的密码；OpenSSL 生成的 `.p12` 和文件密码相同，可以留空 |

四个都没填时，CI 用每次都不同的调试签名，包也能装，但不能覆盖旧版本。

## 本机签名打包（Windows 快速安装）

本机可通过 [tool/build_android.ps1](../tool/build_android.ps1) 直接打出与 CI 同一把签名的 ARM64 Release APK，并可选通过 ADB 覆盖安装到手机：

1. 将 `.p12` 放在 `android/keystore/dictbund.p12`（已在 `.gitignore` 中）。
2. 创建 `android/signing.local.ps1`（已在 `.gitignore` 中），设置签名环境变量：
   ```powershell
   $env:ANDROID_KEYSTORE_PATH     = "$PSScriptRoot\keystore\dictbund.p12"
   $env:ANDROID_KEYSTORE_PASSWORD = "<你的密码>"
   $env:ANDROID_KEY_ALIAS         = "dictbund"
   $env:ANDROID_KEY_PASSWORD      = "<你的密码>"
   ```
3. 在仓库根目录运行：
   ```powershell
   .\tool\build_android.ps1           # 仅打包
   .\tool\build_android.ps1 -Install  # 打包并 adb install -r 覆盖安装
   ```

签名文件一定要自己备份好：丢了以后，新包就没法覆盖安装已经装好的版本了。
