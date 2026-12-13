import Foundation

/// 应用层 String Catalog 分表标识（与 `app/Resources/{Shell,Sheets,Controller}.xcstrings` 一一对应）。
enum AuraL10nTable: String {
    case shell = "Shell"
    case sheets = "Sheets"
    case controller = "Controller"
}

/// 应用层轻量本地化路由：
/// - 仅从 `AuraLocalizationContext.currentLanguage` 读取当前语言，严禁引用 `CursorController` 以避免单例初始化死锁；
/// - 线程安全缓存各语言 `.lproj` 子 `Bundle`，避免重复文件系统查找；
/// - 区分静态词条查表与带 `Locale` 的 64 位安全格式化，防止含字面 `%` 的静态文案误入 `String(format:)`。
enum AuraL10n {
    private final class BundleCacheBox: @unchecked Sendable {
        private let lock = NSLock()
        private var cachedBundles: [ResolvedAuraLanguage: Bundle] = [:]

        func bundle(for language: ResolvedAuraLanguage, resolve: () -> Bundle) -> Bundle {
            lock.lock()
            if let cached = cachedBundles[language] {
                lock.unlock()
                return cached
            }
            lock.unlock()

            let resolved = resolve()

            lock.lock()
            if let existing = cachedBundles[language] {
                lock.unlock()
                return existing
            }
            cachedBundles[language] = resolved
            lock.unlock()
            return resolved
        }
    }

    private static let bundleCache = BundleCacheBox()
    private static let missingSentinel = "\u{0000}__AURA_L10N_MISSING__\u{0000}"

    /// 返回指定语言对应的 `.lproj` 子 `Bundle`（未命中时回退 `Bundle.main`）。
    static func bundle(for language: ResolvedAuraLanguage = AuraLocalizationContext.currentLanguage) -> Bundle {
        bundleCache.bundle(for: language) {
            if let lprojPath = Bundle.main.path(forResource: language.lprojName, ofType: "lproj"),
               let lprojBundle = Bundle(path: lprojPath) {
                return lprojBundle
            }
            return Bundle.main
        }
    }

    /// 按当前语言从指定 String Catalog 分表查询静态文案（目标 `.lproj` → `zh-Hans.lproj` → `Bundle.main` → `key`）。
    static func string(
        _ key: String,
        table: AuraL10nTable,
        language: ResolvedAuraLanguage = AuraLocalizationContext.currentLanguage
    ) -> String {
        let primaryBundle = bundle(for: language)
        let primary = primaryBundle.localizedString(
            forKey: key,
            value: missingSentinel,
            table: table.rawValue
        )
        if primary != missingSentinel {
            return primary
        }

        var fallbackBundle: Bundle?
        if language != .zhHans {
            let zhBundle = bundle(for: .zhHans)
            fallbackBundle = zhBundle
            if zhBundle !== primaryBundle {
                let fallback = zhBundle.localizedString(
                    forKey: key,
                    value: missingSentinel,
                    table: table.rawValue
                )
                if fallback != missingSentinel {
                    return fallback
                }
            }
        }

        if primaryBundle !== Bundle.main && fallbackBundle !== Bundle.main {
            let mainValue = Bundle.main.localizedString(
                forKey: key,
                value: missingSentinel,
                table: table.rawValue
            )
            if mainValue != missingSentinel {
                return mainValue
            }
        }
        return key
    }

    /// 使用显式 `Locale` 与 64 位整数归一化安全格式化字符串（建议词条占位符统一使用 `%lld` / `%llu` / `%@` / `%.1f`）。
    /// 注意：显式传入 `Locale` 后，`%lld` / `%llu` 对 `>= 1000` 数值会按区域规则插入千位分隔符；
    /// 像素尺寸、年份、端口号等非计数数字请先转为 `String` 并使用 `%@` 占位符。
    static func format(
        _ key: String,
        table: AuraL10nTable,
        language: ResolvedAuraLanguage = AuraLocalizationContext.currentLanguage,
        arguments: [CVarArg]
    ) -> String {
        let template = string(key, table: table, language: language)
        guard !arguments.isEmpty else { return template }
        let safeArgs = normalize64BitArguments(arguments)
        return String(format: template, locale: language.locale, arguments: safeArgs)
    }

    // MARK: - Shell 表

    static func shell(_ key: String) -> String {
        string(key, table: .shell)
    }

    static func shell(_ key: String, _ firstArg: CVarArg, _ restArgs: CVarArg...) -> String {
        format(key, table: .shell, arguments: [firstArg] + restArgs)
    }

    static func shell(_ key: String, arguments: [CVarArg]) -> String {
        format(key, table: .shell, arguments: arguments)
    }

    // MARK: - Sheets 表

    static func sheets(_ key: String) -> String {
        string(key, table: .sheets)
    }

    static func sheets(_ key: String, _ firstArg: CVarArg, _ restArgs: CVarArg...) -> String {
        format(key, table: .sheets, arguments: [firstArg] + restArgs)
    }

    static func sheets(_ key: String, arguments: [CVarArg]) -> String {
        format(key, table: .sheets, arguments: arguments)
    }

    // MARK: - Controller 表

    static func controller(_ key: String) -> String {
        string(key, table: .controller)
    }

    static func controller(_ key: String, _ firstArg: CVarArg, _ restArgs: CVarArg...) -> String {
        format(key, table: .controller, arguments: [firstArg] + restArgs)
    }

    static func controller(_ key: String, arguments: [CVarArg]) -> String {
        format(key, table: .controller, arguments: arguments)
    }

    // MARK: - 64-bit Argument Normalization

    /// 将精确类型为 Swift 有符号/无符号整数（`Int`/`Int32`/`Int16`/`Int8`、`UInt`/`UInt32`/`UInt16`/`UInt8`）
    /// 的参数显式提升为 `Int64` / `UInt64`，既避免触发 `NSNumber` 隐式桥接，又防止窄位宽负整数在 `%lld` 下符号扩展损坏。
    private static func normalize64BitArguments(_ arguments: [CVarArg]) -> [CVarArg] {
        arguments.map { arg in
            switch type(of: arg) {
            case is Int.Type:
                if let value = arg as? Int { return Int64(value) }
            case is Int32.Type:
                if let value = arg as? Int32 { return Int64(value) }
            case is Int16.Type:
                if let value = arg as? Int16 { return Int64(value) }
            case is Int8.Type:
                if let value = arg as? Int8 { return Int64(value) }
            case is UInt.Type:
                if let value = arg as? UInt { return UInt64(value) }
            case is UInt32.Type:
                if let value = arg as? UInt32 { return UInt64(value) }
            case is UInt16.Type:
                if let value = arg as? UInt16 { return UInt64(value) }
            case is UInt8.Type:
                if let value = arg as? UInt8 { return UInt64(value) }
            default:
                break
            }
            return arg
        }
    }
}
