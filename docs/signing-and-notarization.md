# AuraCursor Developer ID 签名、Apple 公证与 Homebrew Tap 联动手册
# AuraCursor Developer ID Signing, Apple Notarization & Homebrew Tap Sync Guide

本文档提供中英双语配置指南，说明如何为 AuraCursor 启用 Apple Developer ID 正式签名与公证，以及如何配置 `JingYao152/homebrew-tap` 自动化跨仓联动。未配置证书与 Secrets 时，本地与 GitHub Actions 流水线会自动平滑降级至 `--unsigned` Hardened Runtime 模式。

This bilingual guide explains how to configure Apple Developer ID signing, Apple notarization, and automated `JingYao152/homebrew-tap` synchronization for AuraCursor. When certificates and secrets are not yet configured, both local scripts and GitHub Actions automatically fall back to `--unsigned` Hardened Runtime mode.

---

## 1. 导出 Developer ID Application 证书（`.p12`） / Export Developer ID Certificate (`.p12`)

**中文步骤**
1. 登录 [Apple Developer Certificates](https://developer.apple.com/account/resources/certificates/list)，创建并下载 **Developer ID Application** 证书（`.cer`），双击导入本机「登录」钥匙串（需与生成 CSR 的私钥成对）。
2. 打开「钥匙串访问（Keychain Access）」→「登录」→「我的证书」，选中 `Developer ID Application: <Name> (<TEAMID>)` 及其展开后的私钥，右键「导出 2 个项目…」，保存为 `.p12` 并设置高强度导出密码。
3. 在终端将其编码为单行 Base64（请勿将 `.p12` 或 Base64 内容提交到 Git 仓库）：
   ```bash
   base64 -i DeveloperIDApplication.p12 | tr -d '\n' | pbcopy
   ```

**English Steps**
1. In [Apple Developer Certificates](https://developer.apple.com/account/resources/certificates/list), create and download a **Developer ID Application** certificate (`.cer`), then double-click to import it into your macOS `login` Keychain alongside its private key.
2. Open **Keychain Access** → **login** → **My Certificates**, select `Developer ID Application: <Name> (<TEAMID>)` and its private key, right-click **Export 2 items…**, save as `.p12`, and set a strong export password.
3. Encode the `.p12` as a single-line Base64 string (never commit `.p12` or Base64 output to Git):
   ```bash
   base64 -i DeveloperIDApplication.p12 | tr -d '\n' | pbcopy
   ```

---

## 2. 创建 App Store Connect API Key（`.p8`，CI 首选） / Create App Store Connect API Key (`.p8`, CI Preferred)

**中文步骤**
1. 登录 [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api) →「用户和访问」→「集成」→「App Store Connect API」。
2. 生成新密钥（角色选择 `Developer` 或更高），记录 **Issuer ID**（UUID）与 **Key ID**，并下载仅可下载一次的 `AuthKey_<KEY_ID>.p8`。
3. 编码为 Base64 供 GitHub Actions Secrets 使用：
   ```bash
   base64 -i AuthKey_<KEY_ID>.p8 | tr -d '\n' | pbcopy
   ```

**English Steps**
1. Sign in to [App Store Connect](https://appstoreconnect.apple.com/access/integrations/api) → **Users and Access** → **Integrations** → **App Store Connect API**.
2. Generate a new key (`Developer` role or higher), copy the **Issuer ID** (UUID) and **Key ID**, and download the one-time `AuthKey_<KEY_ID>.p8` file.
3. Encode the `.p8` file to Base64 for GitHub Actions Secrets:
   ```bash
   base64 -i AuthKey_<KEY_ID>.p8 | tr -d '\n' | pbcopy
   ```

---

## 3. GitHub Actions Secrets 清单 / GitHub Actions Secrets Checklist

在 `JingYao152/AuraCursor` 仓库的 **Settings → Secrets and variables → Actions** 中配置以下 Secrets（用于 [`.github/workflows/release.yml`](../.github/workflows/release.yml)）：

Configure the following secrets under **Settings → Secrets and variables → Actions** in `JingYao152/AuraCursor` for [`.github/workflows/release.yml`](../.github/workflows/release.yml):

| Secret Name | Required For | Description (中文 / English) |
| --- | --- | --- |
| `APPLE_DEVELOPER_ID_P12_BASE64` | Developer ID 签名 | `.p12` 证书与私钥的 Base64 编码 / Base64-encoded `.p12` signing certificate & private key |
| `APPLE_DEVELOPER_ID_P12_PASSWORD` | Developer ID 签名 | `.p12` 导出密码 / Export password for the `.p12` bundle |
| `APPLE_TEAM_ID` | Developer ID 签名 | 10 位 Apple Developer Team ID / 10-character Apple Developer Team ID |
| `DEVELOPER_ID_APP` | 可选 / Optional | 指定签名身份全名；留空时自动从临时钥匙串识别 / Explicit signing identity name; auto-detected if omitted |
| `APPLE_API_KEY_ID` | Apple 公证（首选） | App Store Connect API Key ID / App Store Connect API Key ID |
| `APPLE_API_ISSUER_ID` | Apple 公证（首选） | App Store Connect Issuer UUID / App Store Connect Issuer UUID |
| `APPLE_API_KEY_P8_BASE64` | Apple 公证（首选） | `.p8` 私钥 Base64 编码（运行时由 Python 以 `0600` 原子解码并退出销毁） / Base64-encoded `.p8` key (atomically decoded with `0600` and removed on exit) |
| `APPLE_ID` | 公证兜底（仅隔离 CI） | Apple ID 邮箱（仅在未配置 API Key 时启用） / Apple ID email (CI fallback only when API Key is absent) |
| `APPLE_APP_SPECIFIC_PASSWORD` | 公证兜底（仅隔离 CI） | Apple ID 专用密码（仅限隔离 CI） / App-specific password (isolated CI fallback only) |
| `HOMEBREW_TAP_DISPATCH_TOKEN` | Homebrew Tap 联动 | 仅具 `JingYao152/homebrew-tap` 最小权限的 Fine-grained PAT / Minimal-privilege Fine-grained PAT for `JingYao152/homebrew-tap` |

---

## 4. 本地钥匙串 Profile 引导与安全禁令 / Local Keychain Profile Setup & Security Rule

**中文说明**
- 本地维护者请使用 [`scripts/setup-notary-profile.sh`](../scripts/setup-notary-profile.sh) 检查证书并将公证凭据安全存入 macOS 登录钥匙串：
  ```bash
  # 1. 只读检查本机 Developer ID 证书与 Profile 配置指引
  ./scripts/setup-notary-profile.sh --check --profile auracursor-notary

  # 2. 存入 App Store Connect API Key 到钥匙串 Profile（零明文落盘）
  ./scripts/setup-notary-profile.sh --store \
    --profile auracursor-notary \
    --key ~/AuthKey_<KEY_ID>.p8 \
    --key-id <KEY_ID> \
    --issuer <ISSUER_UUID>

  # 3. 执行正式签名 + 公证 + 钉合打包
  DEVELOPER_ID_APP="Developer ID Application: Your Name (TEAMID)" \
  APPLE_TEAM_ID="TEAMID" \
  NOTARY_PROFILE="auracursor-notary" \
  ./scripts/release.sh --require-notarization
  ```
- **安全禁令**：**严禁在本地开发机上通过明文密码环境变量（如 `APPLE_APP_SPECIFIC_PASSWORD`）执行公证**，以免凭据泄漏至 Shell 历史记录或进程环境；本地请始终使用钥匙串 Profile（`NOTARY_PROFILE`）或受保护的 `.p8` 文件（`chmod 600`）。

**English Instructions**
- Local maintainers should use [`scripts/setup-notary-profile.sh`](../scripts/setup-notary-profile.sh) to inspect local certificates and store credentials inside the macOS `login` Keychain:
  ```bash
  # 1. Read-only check of local Developer ID identities and profile guidance
  ./scripts/setup-notary-profile.sh --check --profile auracursor-notary

  # 2. Store App Store Connect API Key in Keychain (zero plaintext in repo)
  ./scripts/setup-notary-profile.sh --store \
    --profile auracursor-notary \
    --key ~/AuthKey_<KEY_ID>.p8 \
    --key-id <KEY_ID> \
    --issuer <ISSUER_UUID>

  # 3. Run signed, notarized, and stapled release build
  DEVELOPER_ID_APP="Developer ID Application: Your Name (TEAMID)" \
  APPLE_TEAM_ID="TEAMID" \
  NOTARY_PROFILE="auracursor-notary" \
  ./scripts/release.sh --require-notarization
  ```
- **Security Prohibition**: **NEVER set plaintext password environment variables (`APPLE_APP_SPECIFIC_PASSWORD`) on local developer machines** to avoid leaking credentials into shell history or process lists. Always use a Keychain profile (`NOTARY_PROFILE`) or a `0600`-protected `.p8` file locally; reserve `APPLE_APP_SPECIFIC_PASSWORD` strictly for isolated CI fallback.

---

## 5. `HOMEBREW_TAP_DISPATCH_TOKEN` 最小权限 PAT 配置 / Minimal-Privilege Fine-Grained PAT

**中文步骤**
1. 前往 GitHub **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**。
2. **Resource owner**：选择 `JingYao152`。
3. **Repository access**：选择 **Only select repositories**，仅勾选 `JingYao152/homebrew-tap`（不要勾选主仓或其他仓库）。
4. **Repository permissions**：仅开启 **Contents: Read and write**（触发 `POST /repos/JingYao152/homebrew-tap/dispatches` 所需的最小权限），其余权限全部保持 `No access`。
5. 设置合理过期时间后生成令牌，填入 `JingYao152/AuraCursor` 的 Actions Secret `HOMEBREW_TAP_DISPATCH_TOKEN`。

**English Steps**
1. Open GitHub **Settings → Developer settings → Personal access tokens → Fine-grained tokens → Generate new token**.
2. **Resource owner**: select `JingYao152`.
3. **Repository access**: choose **Only select repositories** and select `JingYao152/homebrew-tap` only.
4. **Repository permissions**: grant **Contents: Read and write** only (the minimum permission required for `POST /repos/JingYao152/homebrew-tap/dispatches`); leave all other permissions as `No access`.
5. Set an expiration window, generate the token, and save it as the `HOMEBREW_TAP_DISPATCH_TOKEN` Actions secret in `JingYao152/AuraCursor`.

---

## 6. 首次启用正式公证时的 Cask 同步提示 / Transitioning Cask on First Notarized Release

当首次使用 Developer ID + Apple 公证发布正式版时，请同步从 [`packaging/homebrew/auracursor.rb`](../packaging/homebrew/auracursor.rb) 与 `JingYao152/homebrew-tap` 的 `Casks/auracursor.rb` 中移除未公证 Beta 的 `caveats`（`xattr -cr` 提示），因为已公证并钉合（stapled）的包可直接通过 macOS Gatekeeper 校验。

When publishing your first Developer ID signed and Apple-notarized release, remember to remove the unnotarized Beta `caveats` (`xattr -cr` note) from both [`packaging/homebrew/auracursor.rb`](../packaging/homebrew/auracursor.rb) and `Casks/auracursor.rb` in `JingYao152/homebrew-tap`, as notarized and stapled builds pass macOS Gatekeeper directly.
