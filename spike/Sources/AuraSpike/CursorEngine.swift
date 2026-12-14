import CoreFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
#if canImport(AuraCursorCore)
import AuraCursorCore
#endif

typealias CGSConnectionID = Int32

@_silgen_name("CGSMainConnectionID")
private func CGSMainConnectionID() -> CGSConnectionID

@_silgen_name("CGSGetRegisteredCursorDataSize")
private func CGSGetRegisteredCursorDataSize(
    _ cid: CGSConnectionID,
    _ cursorName: UnsafeMutablePointer<CChar>,
    _ size: UnsafeMutablePointer<Int>
) -> CGError

@_silgen_name("CGSCopyRegisteredCursorImages")
private func CGSCopyRegisteredCursorImages(
    _ cid: CGSConnectionID,
    _ cursorName: UnsafeMutablePointer<CChar>,
    _ imageSize: UnsafeMutablePointer<CGSize>?,
    _ hotSpot: UnsafeMutablePointer<CGPoint>?,
    _ frameCount: UnsafeMutablePointer<UInt>?,
    _ frameDuration: UnsafeMutablePointer<CGFloat>?,
    _ imageArray: UnsafeMutablePointer<Unmanaged<CFArray>?>?
) -> CGError

@_silgen_name("CGSRegisterCursorWithImages")
private func CGSRegisterCursorWithImages(
    _ cid: CGSConnectionID,
    _ cursorName: UnsafeMutablePointer<CChar>,
    _ setGlobally: Bool,
    _ instantly: Bool,
    _ cursorSize: CGSize,
    _ hotspot: CGPoint,
    _ frameCount: UInt,
    _ frameDuration: CGFloat,
    _ imageArray: CFArray,
    _ seed: UnsafeMutablePointer<Int32>?
) -> CGError

@_silgen_name("CGSSetRegisteredCursor")
private func CGSSetRegisteredCursor(
    _ cid: CGSConnectionID,
    _ cursorName: UnsafeMutablePointer<CChar>,
    _ seed: UnsafeMutablePointer<Int32>?
) -> CGError

@_silgen_name("CGSRemoveRegisteredCursor")
private func CGSRemoveRegisteredCursor(
    _ cid: CGSConnectionID,
    _ cursorName: UnsafeMutablePointer<CChar>,
    _ unknownFlag: Bool
) -> CGError

@_silgen_name("CGSSetSystemDefinedCursor")
private func CGSSetSystemDefinedCursor(
    _ cid: CGSConnectionID,
    _ cursor: Int32
) -> CGError

@_silgen_name("CoreCursorSet")
private func CoreCursorSet(_ cid: CGSConnectionID, _ cursorID: Int32) -> CGError

@_silgen_name("CGSSetDockCursorOverride")
private func CGSSetDockCursorOverride(_ cid: CGSConnectionID, _ flag: Bool)

@_silgen_name("CGSGetCursorScale")
private func CGSGetCursorScale(_ cid: CGSConnectionID, _ scale: UnsafeMutablePointer<Float>) -> CGError

@_silgen_name("CGSSetCursorScale")
private func CGSSetCursorScale(_ cid: CGSConnectionID, _ scale: Float) -> CGError

struct RegisteredCursor {
    let key: String
    let size: CGSize
    let hotspot: CGPoint
    let frameCount: UInt
    let frameDuration: CGFloat
    let images: [CGImage]
}

enum SpikeError: Error, LocalizedError, CustomStringConvertible {
    case message(String)

    var description: String {
        switch self {
        case .message(let text): return text
        }
    }

    var errorDescription: String? {
        description
    }
}

struct SnapshotManifest: Codable {
    let createdAt: String
    var entries: [String: SnapshotEntry]
}

struct SnapshotEntry: Codable {
    let width: Double
    let height: Double
    let hotspotX: Double
    let hotspotY: Double
    let frameCount: UInt
    let frameDuration: Double
    let images: [String]
}

struct CursorEngineHealthProbe {
    let osVersion: OperatingSystemVersion
    let osVersionString: String
    let connectionID: CGSConnectionID
    let key: String
    let isReadable: Bool
    let errorMessage: String?
}

struct RoleCGSProbeResult {
    let key: String
    let isReadable: Bool
    let errorMessage: String?
}

final class CursorEngine {
    static let defaultKeys = [
        "com.apple.coregraphics.Arrow",
        "com.apple.coregraphics.ArrowS",
        "com.apple.coregraphics.IBeam",
        "com.apple.coregraphics.IBeamS",
        "com.apple.cursor.13",
        "com.apple.coregraphics.Wait",
        "com.apple.cursor.4",
        "com.apple.cursor.40",
        "com.apple.cursor.20",
        "com.apple.cursor.3",
        "com.apple.cursor.32",
        "com.apple.cursor.28",
        "com.apple.cursor.34",
        "com.apple.cursor.30",
        "com.apple.cursor.39"
    ]

    /// 按 macOS 版本与可读性解析核心角色对应的 CGS 键名
    func probeRoleKey(primary: String, sVariant: String? = nil) -> RoleCGSProbeResult {
        let osVersion = ProcessInfo.processInfo.operatingSystemVersion
        if osVersion.majorVersion >= 26, let sVariant {
            if (try? copy(key: sVariant)) != nil {
                return RoleCGSProbeResult(key: sVariant, isReadable: true, errorMessage: nil)
            }
        }
        do {
            _ = try copy(key: primary)
            return RoleCGSProbeResult(key: primary, isReadable: true, errorMessage: nil)
        } catch {
            return RoleCGSProbeResult(key: primary, isReadable: false, errorMessage: Self.errorText(error))
        }
    }

    private static func errorText(_ error: Error) -> String {
        if let localized = (error as? LocalizedError)?.errorDescription, !localized.isEmpty {
            return localized
        }
        return AuraLocalizationContext.localized(
            zhHans: "底层光标引擎发生未知错误",
            en: "An unexpected cursor engine error occurred"
        )
    }

    private let cid: CGSConnectionID

    init() {
        cid = CGSMainConnectionID()
    }

    var connectionDescription: String {
        "CGS connection \(cid), macOS \(ProcessInfo.processInfo.operatingSystemVersionString)"
    }

    func copy(key: String) throws -> RegisteredCursor {
        var name = Array(key.utf8CString)
        var byteCount = 0
        let sizeError = name.withUnsafeMutableBufferPointer { buffer in
            CGSGetRegisteredCursorDataSize(cid, buffer.baseAddress!, &byteCount)
        }
        guard sizeError == .success, byteCount > 0 else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "\(key)：无法读取系统光标数据大小（错误码 \(sizeError.rawValue)，字节数 \(byteCount)）",
                    en: "\(key): cursor data size unavailable (error \(sizeError.rawValue), bytes \(byteCount))"
                )
            )
        }

        var size = CGSize.zero
        var hotspot = CGPoint.zero
        var frameCount: UInt = 0
        var frameDuration: CGFloat = 0
        var arrayRef: Unmanaged<CFArray>?
        let copyError = name.withUnsafeMutableBufferPointer { buffer in
            CGSCopyRegisteredCursorImages(
                cid,
                buffer.baseAddress!,
                &size,
                &hotspot,
                &frameCount,
                &frameDuration,
                &arrayRef
            )
        }
        guard copyError == .success, let owned = arrayRef?.takeRetainedValue() else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "\(key)：读取系统光标图像失败（错误码 \(copyError.rawValue)）",
                    en: "\(key): failed to copy registered cursor images (error \(copyError.rawValue))"
                )
            )
        }

        var images: [CGImage] = []
        for object in (owned as NSArray) {
            if CFGetTypeID(object as CFTypeRef) == CGImage.typeID {
                images.append(object as! CGImage)
            }
        }
        guard !images.isEmpty, frameCount > 0 else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "\(key)：系统光标图像列表或帧数为空",
                    en: "\(key): empty cursor image array or frame count"
                )
            )
        }
        return RegisteredCursor(
            key: key,
            size: size,
            hotspot: hotspot,
            frameCount: frameCount,
            frameDuration: frameDuration,
            images: images
        )
    }

    func printStatus(keys: [String]) {
        print(connectionDescription)
        for key in keys {
            do {
                let cursor = try copy(key: key)
                print(
                    "\(key): ok size=\(Int(cursor.size.width))x\(Int(cursor.size.height)) " +
                    "hotspot=(\(Int(cursor.hotspot.x)),\(Int(cursor.hotspot.y))) " +
                    "frames=\(cursor.frameCount) duration=\(cursor.frameDuration) images=\(cursor.images.count)"
                )
            } catch {
                print("\(key): \(error)")
            }
        }
    }

    /// 增量合并快照：若目标目录已有 `manifest.json`，保留已有键的原始系统快照，仅补充缺失键。
    /// - Parameters:
    ///   - keys: 需要快照的 CGS 光标键名列表
    ///   - directory: 快照目录
    ///   - requireAll: 为 `true` 时，任一请求键未能成功生成完整快照即抛出错误
    func snapshot(keys: [String], to directory: URL, requireAll: Bool = false) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let manifestURL = directory.appendingPathComponent("manifest.json")
        var manifest: SnapshotManifest
        if let existingData = try? Data(contentsOf: manifestURL),
           let decoded = try? JSONDecoder().decode(SnapshotManifest.self, from: existingData) {
            manifest = decoded
        } else {
            manifest = SnapshotManifest(
                createdAt: ISO8601DateFormatter().string(from: Date()),
                entries: [:]
            )
        }

        var newlySnapshotted = 0
        var keyErrors: [String: Error] = [:]
        for key in keys {
            if let existing = manifest.entries[key] {
                let allExist = !existing.images.isEmpty && existing.images.allSatisfy {
                    FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
                }
                if allExist {
                    continue
                }
                // 防止已应用自定义光标但磁盘 PNG 被删时，误将当前自定义光标覆盖存为原始系统快照
                throw SpikeError.message(
                    AuraLocalizationContext.localized(
                        zhHans: "\(key): 已有快照记录但 PNG 文件缺失，请先恢复该系统光标后再重新应用",
                        en: "\(key): snapshot record exists but PNG files are missing; restore this system cursor before applying again"
                    )
                )
            }
            do {
                let cursor = try copy(key: key)
                var names: [String] = []
                for (index, image) in cursor.images.enumerated() {
                    let name = "\(key.replacingOccurrences(of: "/", with: "_"))-\(index).png"
                    try writePNG(image, to: directory.appendingPathComponent(name))
                    names.append(name)
                }
                manifest.entries[key] = SnapshotEntry(
                    width: Double(cursor.size.width),
                    height: Double(cursor.size.height),
                    hotspotX: Double(cursor.hotspot.x),
                    hotspotY: Double(cursor.hotspot.y),
                    frameCount: cursor.frameCount,
                    frameDuration: Double(cursor.frameDuration),
                    images: names
                )
                newlySnapshotted += 1
                print("snapshotted \(key): \(names.count) image(s)")
            } catch {
                keyErrors[key] = error
                print("snapshot skipped \(key): \(error)")
            }
        }

        if requireAll {
            let missing = keys.filter { key in
                guard let entry = manifest.entries[key], !entry.images.isEmpty else { return true }
                return !entry.images.allSatisfy {
                    FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path)
                }
            }
            if !missing.isEmpty {
                let detail = missing.map { key in
                    if let err = keyErrors[key] {
                        return "\(key) (\(Self.errorText(err)))"
                    }
                    return key
                }.joined(separator: ", ")
                throw SpikeError.message(
                    AuraLocalizationContext.localized(
                        zhHans: "必需光标键快照创建失败：\(detail)",
                        en: "Snapshot failed for required key(s): \(detail)"
                    )
                )
            }
        }

        guard !manifest.entries.isEmpty else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "未能创建任何系统光标快照，已拒绝继续操作",
                    en: "No system cursor could be snapshotted; refusing to continue"
                )
            )
        }
        if newlySnapshotted > 0 || !FileManager.default.fileExists(atPath: manifestURL.path) {
            let data = try JSONEncoder().encode(manifest)
            try data.write(to: manifestURL, options: .atomic)
        }
    }

    func snapshotKeys(at directory: URL) -> [String] {
        let manifestURL = directory.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(SnapshotManifest.self, from: data) else {
            return []
        }
        return Array(manifest.entries.keys)
    }

    /// 清理指定键在 `manifest.json` 中的快照记录及其磁盘 PNG（用于单角色快照损坏走系统默认回退后解除死锁）
    func pruneSnapshotEntry(key: String, from directory: URL) {
        let manifestURL = directory.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              var manifest = try? JSONDecoder().decode(SnapshotManifest.self, from: data),
              let removed = manifest.entries.removeValue(forKey: key) else {
            return
        }
        for name in removed.images {
            try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
        }
        if manifest.entries.isEmpty {
            try? FileManager.default.removeItem(at: directory)
        } else if let updated = try? JSONEncoder().encode(manifest) {
            try? updated.write(to: manifestURL, options: .atomic)
        }
    }

    func apply(key: String, imageURL: URL, hotspot: CGPoint, keep: Bool, hold: Int = 0) throws -> URL {
        let image = try readPNG(imageURL)
        return try apply(key: key, image: image, hotspot: hotspot, keep: keep, hold: hold)
    }

    func probeHealth(key: String) -> CursorEngineHealthProbe {
        let info = ProcessInfo.processInfo
        do {
            _ = try copy(key: key)
            return CursorEngineHealthProbe(
                osVersion: info.operatingSystemVersion,
                osVersionString: info.operatingSystemVersionString,
                connectionID: cid,
                key: key,
                isReadable: true,
                errorMessage: nil
            )
        } catch {
            return CursorEngineHealthProbe(
                osVersion: info.operatingSystemVersion,
                osVersionString: info.operatingSystemVersionString,
                connectionID: cid,
                key: key,
                isReadable: false,
                errorMessage: Self.errorText(error)
            )
        }
    }

    func hasValidSnapshot(at directory: URL, key: String) -> Bool {
        let manifestURL = directory.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(SnapshotManifest.self, from: data),
              let entry = manifest.entries[key],
              !entry.images.isEmpty else {
            return false
        }
        return entry.images.allSatisfy { name in
            FileManager.default.fileExists(atPath: directory.appendingPathComponent(name).path)
        }
    }

    func matchesCurrentCursor(
        key: String,
        expectedSize: CGSize,
        expectedHotspot: CGPoint,
        expectedFrameCount: UInt
    ) -> Bool {
        guard let current = try? copy(key: key) else { return false }
        let sizeMatch = abs(current.size.width - expectedSize.width) < 0.5 &&
            abs(current.size.height - expectedSize.height) < 0.5
        let hotspotMatch = abs(current.hotspot.x - expectedHotspot.x) < 0.5 &&
            abs(current.hotspot.y - expectedHotspot.y) < 0.5
        return sizeMatch && hotspotMatch && current.frameCount == expectedFrameCount
    }

    func fallbackToSystemArrow(key: String, disableDockOverride: Bool = true) {
        try? remove(key: key, disableDockOverride: disableDockOverride)
        resetCoreCursors()
        if disableDockOverride {
            CGSSetDockCursorOverride(cid, false)
        }
        _ = CGSSetSystemDefinedCursor(cid, 0)
    }

    func apply(
        key: String,
        image: CGImage,
        hotspot: CGPoint,
        snapshotDirectory: URL? = nil,
        keep: Bool,
        hold: Int = 0,
        refresh: Bool = true,
        allowSnapshotCreation: Bool = true
    ) throws -> URL {
        try apply(
            key: key,
            spriteSheet: image,
            size: CGSize(width: image.width, height: image.height),
            hotspot: hotspot,
            frameCount: 1,
            frameDuration: 0,
            snapshotDirectory: snapshotDirectory,
            keep: keep,
            hold: hold,
            refresh: refresh,
            allowSnapshotCreation: allowSnapshotCreation
        )
    }

    func apply(
        key: String,
        spriteSheet: CGImage,
        size: CGSize,
        hotspot: CGPoint,
        frameCount: UInt,
        frameDuration: TimeInterval,
        additionalSheets: [CGImage] = [],
        snapshotDirectory: URL? = nil,
        keep: Bool,
        hold: Int = 0,
        refresh: Bool = true,
        allowSnapshotCreation: Bool = true
    ) throws -> URL {
        let expectedHeight = size.height * CGFloat(frameCount)
        guard frameCount >= 1,
              frameCount <= 500,
              frameDuration >= 0,
              spriteSheet.width > 0,
              spriteSheet.height > 0,
              CGFloat(spriteSheet.width) == size.width,
              CGFloat(spriteSheet.height) == expectedHeight else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "光标帧表尺寸无效：\(spriteSheet.width)×\(spriteSheet.height)，共 \(frameCount) 帧，单帧预期 \(Int(size.width))×\(Int(size.height))",
                    en: "Invalid cursor sprite sheet: \(spriteSheet.width)×\(spriteSheet.height) for \(frameCount) frame(s) at \(Int(size.width))×\(Int(size.height))"
                )
            )
        }

        let targetSnapshotDir = snapshotDirectory ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-spike-\(UUID().uuidString)", isDirectory: true)
        let reusedExistingSnapshot = snapshotDirectory != nil && hasValidSnapshot(at: targetSnapshotDir, key: key)
        if !reusedExistingSnapshot {
            guard allowSnapshotCreation else {
                throw SpikeError.message(
                    AuraLocalizationContext.localized(
                        zhHans: "\(key): 当前角色已处于自定义状态但原始快照缺失，请先恢复该系统光标后再重新应用",
                        en: "\(key): this role is already customized but its original snapshot is missing; restore the system cursor before applying again"
                    )
                )
            }
            try snapshot(keys: [key], to: targetSnapshotDir, requireAll: true)
        }
        resetCoreCursors()
        var applied = false
        defer {
            if !applied {
                try? restore(keys: [key], from: targetSnapshotDir, pruneRestoredKeys: !reusedExistingSnapshot)
            }
        }

        // macOS 15's cursor compositor displays registered images with red and
        // blue swapped; compensate once at the CGS boundary so previews and
        // restored snapshots keep their original colors.
        guard let displayImage = redBlueSwapped(spriteSheet) else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "无法准备用于注册的光标图像",
                    en: "Unable to prepare cursor image for registration"
                )
            )
        }
        let rawDisplayImages = [displayImage] + additionalSheets.compactMap(redBlueSwapped)
        let clamped = CGSAnimationClamper.clampVerticalStrips(
            images: rawDisplayImages,
            frameCount: frameCount,
            frameDuration: CGFloat(frameDuration)
        )
        let displayImages = clamped.images
        let effectiveFrameCount = clamped.frameCount
        let effectiveFrameDuration = clamped.frameDuration
        try register(
            key: key,
            images: displayImages,
            size: size,
            hotspot: hotspot,
            frameCount: effectiveFrameCount,
            frameDuration: effectiveFrameDuration
        )
        if refresh {
            refreshCursor()
        }
        if hold > 0 {
            Thread.sleep(forTimeInterval: TimeInterval(hold))
        }

        let readback = try copy(key: key)
        let sameSize = readback.size == size
        let sameHotspot = readback.hotspot == hotspot
        let sameFrames = readback.frameCount == effectiveFrameCount
        print(
            "readback \(key): size=\(sameSize ? "ok" : "mismatch") " +
            "hotspot=\(sameHotspot ? "ok" : "mismatch") " +
            "frames=\(sameFrames ? "ok" : "mismatch (\(readback.frameCount) != \(effectiveFrameCount))")"
        )
        applied = true

        if keep {
            print("kept applied. restore with: aura-spike restore --snapshot \(targetSnapshotDir.path)")
        } else {
            try restore(keys: [key], from: targetSnapshotDir)
            print("restored from \(targetSnapshotDir.path)")
        }
        return targetSnapshotDir
    }

    func applyTest(key: String, size: Int, hotspot: CGPoint, keep: Bool, hold: Int = 0) throws -> URL {
        guard size >= 16, let image = makeTestImage(size: size) else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "无法创建 \(size)×\(size) 测试光标图像",
                    en: "Unable to create \(size)×\(size) test cursor image"
                )
            )
        }
        return try apply(key: key, image: image, hotspot: hotspot, keep: keep, hold: hold)
    }

    private func makeTestImage(size: Int) -> CGImage? {
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: nil,
            width: size,
            height: size,
            bitsPerComponent: 8,
            bytesPerRow: size * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        let side = CGFloat(size)
        context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: side, height: side))
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 4, y: 4, width: side - 8, height: side - 8))
        context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
        context.fill(CGRect(x: 8, y: 8, width: side - 16, height: side - 16))
        return context.makeImage()
    }

    private func resetCoreCursors() {
        // 注意：不可调用 `CoreCursorUnregisterAll(cid)`，否则会将 WindowServer 中全部 10 个
        // `com.apple.cursor.*` 系统角色（手型/十字/禁止/后台/帮助/5 个缩放移动角色）一并注销为 1007。
        for index in 0..<44 {
            _ = CoreCursorSet(cid, Int32(index))
        }
    }

    func refreshCursor() {
        CGSSetDockCursorOverride(cid, true)
        var scale: Float = 1
        if CGSGetCursorScale(cid, &scale) == .success {
            _ = CGSSetCursorScale(cid, scale + 0.01)
            _ = CGSSetCursorScale(cid, scale)
        }
        _ = CGSSetSystemDefinedCursor(cid, 0)
    }

    func currentCursorScale() -> Float {
        var scale: Float = 1.0
        guard CGSGetCursorScale(cid, &scale) == .success, scale.isFinite, scale > 0 else {
            return 1.0
        }
        return scale
    }

    @discardableResult
    func setCursorScale(_ scale: Float) -> Bool {
        let clamped = min(max(scale.isFinite ? scale : 1.0, 1.0), 3.0)
        return CGSSetCursorScale(cid, clamped) == .success
    }

    func restore(keys: [String], from directory: URL, pruneRestoredKeys: Bool = false) throws {
        let manifestURL = directory.appendingPathComponent("manifest.json")
        let data = try Data(contentsOf: manifestURL)
        var manifest = try JSONDecoder().decode(SnapshotManifest.self, from: data)

        var succeededKeys: [String] = []
        var pngsToDelete: [String] = []
        var errors: [(String, Error)] = []

        for key in keys {
            do {
                guard let entry = manifest.entries[key] else {
                    print("no snapshot for \(key); removing registered cursor")
                    try remove(key: key, disableDockOverride: false)
                    succeededKeys.append(key)
                    continue
                }
                let rawImages = try entry.images.map { name in
                    try readPNG(directory.appendingPathComponent(name))
                }
                let clamped = CGSAnimationClamper.clampVerticalStrips(
                    images: rawImages,
                    frameCount: entry.frameCount,
                    frameDuration: CGFloat(entry.frameDuration)
                )
                let images = clamped.images
                let restoreFrameCount = clamped.frameCount
                let restoreFrameDuration = clamped.frameDuration
                try register(
                    key: key,
                    images: images,
                    size: CGSize(width: entry.width, height: entry.height),
                    hotspot: CGPoint(x: entry.hotspotX, y: entry.hotspotY),
                    frameCount: restoreFrameCount,
                    frameDuration: restoreFrameDuration
                )
                print("restored \(key)")
                succeededKeys.append(key)
                if pruneRestoredKeys {
                    pngsToDelete.append(contentsOf: entry.images)
                    manifest.entries.removeValue(forKey: key)
                }
            } catch {
                errors.append((key, error))
            }
        }

        if pruneRestoredKeys && !succeededKeys.isEmpty {
            for name in pngsToDelete {
                try? FileManager.default.removeItem(at: directory.appendingPathComponent(name))
            }
            if manifest.entries.isEmpty && errors.isEmpty {
                try? FileManager.default.removeItem(at: directory)
            } else if let updated = try? JSONEncoder().encode(manifest) {
                try? updated.write(to: manifestURL, options: .atomic)
            }
        }

        resetCoreCursors()
        let remainingKeys = pruneRestoredKeys
            ? Set(manifest.entries.keys)
            : Set(manifest.entries.keys).subtracting(succeededKeys)
        if remainingKeys.isEmpty {
            CGSSetDockCursorOverride(cid, false)
        }
        _ = CGSSetSystemDefinedCursor(cid, 0)

        if !errors.isEmpty {
            let detail = errors.map { "\($0.0): \(Self.errorText($0.1))" }.joined(separator: "; ")
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "恢复以下系统光标键失败：\(detail)",
                    en: "Failed to restore cursor key(s): \(detail)"
                )
            )
        }
    }

    func restoreAll(from directory: URL) throws {
        let keys = snapshotKeys(at: directory)
        guard !keys.isEmpty else { return }
        try restore(keys: keys, from: directory, pruneRestoredKeys: true)
    }

    func remove(key: String, disableDockOverride: Bool = true) throws {
        var name = Array(key.utf8CString)
        let error = name.withUnsafeMutableBufferPointer { buffer in
            CGSRemoveRegisteredCursor(cid, buffer.baseAddress!, false)
        }
        if error == .success {
            print("removed \(key)")
            resetCoreCursors()
            if disableDockOverride {
                CGSSetDockCursorOverride(cid, false)
            }
            _ = CGSSetSystemDefinedCursor(cid, 0)
            return
        }

        let fallback = CGSSetSystemDefinedCursor(cid, 0)
        resetCoreCursors()
        if disableDockOverride {
            CGSSetDockCursorOverride(cid, false)
        }
        print("remove \(key) returned \(error.rawValue); system arrow fallback returned \(fallback.rawValue)")
    }

    func showSystemCursor(id: Int32) {
        _ = CoreCursorSet(cid, id)
        _ = CGSSetSystemDefinedCursor(cid, id)
        CGSSetDockCursorOverride(cid, true)
        var scale: Float = 1
        if CGSGetCursorScale(cid, &scale) == .success {
            _ = CGSSetCursorScale(cid, scale + 0.01)
            _ = CGSSetCursorScale(cid, scale)
        }
        print("requested system cursor \(id)")
    }

    func scaled(_ image: CGImage, factor: Int) -> CGImage? {
        guard factor > 1 else { return image }
        let width = image.width * factor
        let height = image.height * factor
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.interpolationQuality = .high
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        return context.makeImage()
    }

    private func redBlueSwapped(_ image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ), let data = context.data else { return nil }

        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let bytes = data.assumingMemoryBound(to: UInt8.self)
        for index in stride(from: 0, to: width * height * 4, by: 4) {
            let red = bytes[index]
            bytes[index] = bytes[index + 2]
            bytes[index + 2] = red
        }
        return context.makeImage()
    }

    private func register(
        key: String,
        images: [CGImage],
        size: CGSize,
        hotspot: CGPoint,
        frameCount: UInt,
        frameDuration: CGFloat
    ) throws {        var name = Array(key.utf8CString)
        var seed: Int32 = 0
        let error = name.withUnsafeMutableBufferPointer { buffer in
            CGSRegisterCursorWithImages(
                cid,
                buffer.baseAddress!,
                true,
                true,
                size,
                hotspot,
                frameCount,
                frameDuration,
                images as CFArray,
                &seed
            )
        }
        guard error == .success else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "\(key)：注册系统光标失败（错误码 \(error.rawValue)）",
                    en: "\(key): failed to register cursor (error \(error.rawValue))"
                )
            )
        }

        let activateError = name.withUnsafeMutableBufferPointer { buffer in
            CGSSetRegisteredCursor(cid, buffer.baseAddress!, &seed)
        }
        if activateError != .success {
            print("warning: \(key): activate returned \(activateError.rawValue)")
        }
    }

    func writePNG(_ image: CGImage, to url: URL) throws {
        guard let destination = CGImageDestinationCreateWithURL(
            url as CFURL,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "无法创建 PNG 输出文件：\(url.path)",
                    en: "Unable to create PNG destination: \(url.path)"
                )
            )
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "无法写入 PNG 文件：\(url.path)",
                    en: "Unable to write PNG file: \(url.path)"
                )
            )
        }
    }

    private func readPNG(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw SpikeError.message(
                AuraLocalizationContext.localized(
                    zhHans: "无法读取光标图像文件：\(url.path)",
                    en: "Unable to read cursor image file: \(url.path)"
                )
            )
        }
        return image
    }
}
