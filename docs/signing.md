# 安卓签名

安卓包用一把固定的签名，装新包可以直接覆盖旧的，词典和设置都留着。

签名文件由 Zack 自己生成（PKCS12，`.p12`），只存在他的电脑和仓库的 Actions Secrets 里，不进仓库。打包时 CI 把它解码到临时文件夹，用完就删。

| Secret | 是什么 |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | 签名文件（`.p12` 或 `.jks`）整个转成的 base64 文本 |
| `ANDROID_KEYSTORE_PASSWORD` | 签名文件的密码 |
| `ANDROID_KEY_ALIAS` | 文件里那把密钥的名字（别名），现在是 `dictbund` |
| `ANDROID_KEY_PASSWORD` | 密钥本身的密码；OpenSSL 生成的 `.p12` 和文件密码相同，可以留空 |

四个都没填时，CI 用每次都不同的调试签名，包也能装，但不能覆盖旧版本。

签名文件一定要自己备份好：丢了以后，新包就没法覆盖安装已经装好的版本了。
