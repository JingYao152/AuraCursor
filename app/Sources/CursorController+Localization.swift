import Foundation

extension CursorController {
    /// 根据当前偏好解析出的生效语言（`.zhHans` 或 `.en`）。
    var resolvedLanguage: ResolvedAuraLanguage {
        preferences.appLanguage.resolved()
    }

    /// 供 SwiftUI 根视图注入 `.environment(\.locale, ...)` 的生效区域设置。
    var effectiveLocale: Locale {
        resolvedLanguage.locale
    }

    /// 将当前偏好语言同步至核心层进程级本地化上下文。
    func syncLocalizationContext() {
        AuraLocalizationContext.setProcessLanguage(resolvedLanguage)
    }

    /// 更新并持久化应用语言偏好，同步进程语言上下文并刷新依赖语言的运行时状态。
    /// 说明：第一波基座严格遵守 `CursorController.swift` 仅在 `init` 新增 1 行的隔离约束，
    /// `crashRecoveryNotice` 当前在该文件内为 `private(set)`，其即时重刷将在第二波本地化 `CursorController.swift` 时一并解锁接入。
    func setAppLanguage(_ language: AuraLanguage) {
        let nextResolved = language.resolved()
        let preferenceChanged = preferences.appLanguage != language
        let processLanguageChanged = AuraLocalizationContext.processLanguage != nextResolved
        guard preferenceChanged || processLanguageChanged else { return }

        // 先更新核心层进程语言，确保同步响应 `@Published var preferences` 或 `objectWillChange` 的订阅者与重绘立即读取新语言。
        if processLanguageChanged {
            AuraLocalizationContext.setProcessLanguage(nextResolved)
        }
        if preferenceChanged {
            preferences.appLanguage = language
            preferencesStore.save(preferences)
        } else {
            // 偏好值未变但系统语言变化导致生效语言改变时，显式通知视图树刷新 `effectiveLocale`。
            objectWillChange.send()
        }

        if processLanguageChanged {
            loginItemManager.refreshStatus(expectedEnabled: sessionState.wantsLaunchAtLogin)
            runHealthCheck()
        }
    }
}
