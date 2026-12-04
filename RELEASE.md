# 看图 1.1.0 独立分发

## 产物

运行：

```bash
./release.sh
```

生成：

- `dist/看图-1.1.0.dmg`：拖入 Applications 安装
- `dist/看图-1.1.0.zip`
- `dist/SHA256SUMS`

## 正式签名与公证

独立分发建议使用 Developer ID，而不是 ad-hoc：

```bash
DEVELOPER_ID_APPLICATION="Developer ID Application: Your Name (TEAMID)" \
NOTARY_PROFILE="notary-profile" \
./release.sh
```

`NOTARY_PROFILE` 由 `xcrun notarytool store-credentials` 创建。脚本会：

1. Release 构建 arm64 + x86_64；
2. 使用 Hardened Runtime + App Sandbox entitlement 签名；
3. 提交 Apple 公证并 staple；
4. 生成 DMG、ZIP、SHA256SUMS。

没有证书时脚本仍能生成 ad-hoc 构建，但外部分发会触发 Gatekeeper 警告，只能作为开发/内部测试包。

## 上传 GitHub Release

仓库：https://github.com/zhangjiawang/kantu

当前 Release：https://github.com/zhangjiawang/kantu/releases/tag/v1.1.0

1. 打 tag：`git tag v1.1.0 && git push origin main --tags`
2. 新建 GitHub Release，上传：
   - `dist/看图-1.1.0.dmg`（GitHub 资产名：`kantu-1.1.0.dmg`）
   - `dist/看图-1.1.0.zip`（GitHub 资产名：`kantu-1.1.0.zip`）
   - `SHA256SUMS`（内容使用 GitHub 资产名）
3. GitHub 会剥离资产名中的中文，因此 Release 下载名使用 `kantu-*`，本地文件仍保留中文名。
4. 官网下载按钮直接链接到 GitHub Release 的 DMG/ZIP 固定链接。

## 标识

- 显示名：看图
- Bundle ID：`com.jiawang.kantu`
- 最低系统：macOS 15.0
- App Sandbox：开启
- 分类：图片查看器

Bundle ID 一旦对外发布不建议再改，否则沙盒容器、偏好和书签会重建。

## Gatekeeper

未公证的包首次打开可能需要右键 → 打开。正式发布应完成 Developer ID 签名 + 公证，避免要求用户绕过 Gatekeeper。
