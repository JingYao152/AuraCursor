import CoreFoundation
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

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

@_silgen_name("CoreCursorUnregisterAll")
private func CoreCursorUnregisterAll(_ cid: CGSConnectionID) -> CGError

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

enum SpikeError: Error, CustomStringConvertible {
    case message(String)

    var description: String {
        switch self {
        case .message(let text): return text
        }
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

final class CursorEngine {
    static let defaultKeys = [
        "com.apple.coregraphics.Arrow",
        "com.apple.coregraphics.ArrowS",
        "com.apple.coregraphics.IBeam",
        "com.apple.coregraphics.IBeamS"
    ]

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
            throw SpikeError.message("\(key): data size unavailable (error \(sizeError.rawValue), bytes \(byteCount))")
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
            throw SpikeError.message("\(key): copy failed (error \(copyError.rawValue))")
        }

        var images: [CGImage] = []
        for object in (owned as NSArray) {
            if CFGetTypeID(object as CFTypeRef) == CGImage.typeID {
                images.append(object as! CGImage)
            }
        }
        guard !images.isEmpty, frameCount > 0 else {
            throw SpikeError.message("\(key): empty image array or frame count")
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

    func snapshot(keys: [String], to directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var manifest = SnapshotManifest(
            createdAt: ISO8601DateFormatter().string(from: Date()),
            entries: [:]
        )

        for key in keys {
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
                print("snapshotted \(key): \(names.count) image(s)")
            } catch {
                print("snapshot skipped \(key): \(error)")
            }
        }

        guard !manifest.entries.isEmpty else {
            throw SpikeError.message("no cursor could be snapshotted; refusing to continue")
        }
        let data = try JSONEncoder().encode(manifest)
        try data.write(to: directory.appendingPathComponent("manifest.json"), options: .atomic)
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
                errorMessage: "\(error)"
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

    func fallbackToSystemArrow(key: String) {
        try? remove(key: key)
        resetCoreCursors()
        CGSSetDockCursorOverride(cid, false)
        _ = CGSSetSystemDefinedCursor(cid, 0)
    }

    func apply(
        key: String,
        image: CGImage,
        hotspot: CGPoint,
        snapshotDirectory: URL? = nil,
        keep: Bool,
        hold: Int = 0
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
            hold: hold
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
        hold: Int = 0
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
                "invalid sprite sheet: \(spriteSheet.width)x\(spriteSheet.height), " +
                "\(frameCount) frame(s) at \(Int(size.width))x\(Int(size.height))"
            )
        }

        let targetSnapshotDir = snapshotDirectory ?? FileManager.default.temporaryDirectory
            .appendingPathComponent("aura-spike-\(UUID().uuidString)", isDirectory: true)
        let reusedExistingSnapshot = snapshotDirectory != nil && hasValidSnapshot(at: targetSnapshotDir, key: key)
        if !reusedExistingSnapshot {
            try snapshot(keys: [key], to: targetSnapshotDir)
        }
        resetCoreCursors()
        var applied = false
        defer {
            if !applied {
                try? restore(keys: [key], from: targetSnapshotDir)
            }
        }

        // macOS 15's cursor compositor displays registered images with red and
        // blue swapped; compensate once at the CGS boundary so previews and
        // restored snapshots keep their original colors.
        guard let displayImage = redBlueSwapped(spriteSheet) else {
            throw SpikeError.message("cannot prepare cursor image")
        }
        let displayImages = [displayImage] + additionalSheets.compactMap(redBlueSwapped)
        try register(
            key: key,
            images: displayImages,
            size: size,
            hotspot: hotspot,
            frameCount: frameCount,
            frameDuration: CGFloat(frameDuration)
        )
        refreshCursor()
        if hold > 0 {
            Thread.sleep(forTimeInterval: TimeInterval(hold))
        }

        let readback = try copy(key: key)
        let sameSize = readback.size == size
        let sameHotspot = readback.hotspot == hotspot
        let sameFrames = readback.frameCount == frameCount
        print(
            "readback \(key): size=\(sameSize ? "ok" : "mismatch") " +
            "hotspot=\(sameHotspot ? "ok" : "mismatch") " +
            "frames=\(sameFrames ? "ok" : "mismatch (\(readback.frameCount) != \(frameCount))")"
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
            throw SpikeError.message("cannot create \(size)x\(size) test image")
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
        _ = CoreCursorUnregisterAll(cid)
        for index in 0..<44 {
            _ = CoreCursorSet(cid, Int32(index))
        }
    }

    private func refreshCursor() {
        CGSSetDockCursorOverride(cid, true)
        var scale: Float = 1
        if CGSGetCursorScale(cid, &scale) == .success {
            _ = CGSSetCursorScale(cid, scale + 0.01)
            _ = CGSSetCursorScale(cid, scale)
        }
        _ = CGSSetSystemDefinedCursor(cid, 0)
    }

    func restore(keys: [String], from directory: URL) throws {
        let manifestURL = directory.appendingPathComponent("manifest.json")
        let data = try Data(contentsOf: manifestURL)
        let manifest = try JSONDecoder().decode(SnapshotManifest.self, from: data)

        for key in keys {
            guard let entry = manifest.entries[key] else {
                print("no snapshot for \(key); removing registered cursor")
                try remove(key: key)
                continue
            }
            let images = try entry.images.map { name in
                try readPNG(directory.appendingPathComponent(name))
            }
            try register(
                key: key,
                images: images,
                size: CGSize(width: entry.width, height: entry.height),
                hotspot: CGPoint(x: entry.hotspotX, y: entry.hotspotY),
                frameCount: entry.frameCount,
                frameDuration: CGFloat(entry.frameDuration)
            )
            print("restored \(key)")
        }

        resetCoreCursors()
        CGSSetDockCursorOverride(cid, false)
        _ = CGSSetSystemDefinedCursor(cid, 0)
    }

    func remove(key: String) throws {
        var name = Array(key.utf8CString)
        let error = name.withUnsafeMutableBufferPointer { buffer in
            CGSRemoveRegisteredCursor(cid, buffer.baseAddress!, false)
        }
        if error == .success {
            print("removed \(key)")
            resetCoreCursors()
            CGSSetDockCursorOverride(cid, false)
            _ = CGSSetSystemDefinedCursor(cid, 0)
            return
        }

        let fallback = CGSSetSystemDefinedCursor(cid, 0)
        resetCoreCursors()
        CGSSetDockCursorOverride(cid, false)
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
            throw SpikeError.message("\(key): register failed (error \(error.rawValue))")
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
            throw SpikeError.message("cannot create PNG destination \(url.path)")
        }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else {
            throw SpikeError.message("cannot write PNG \(url.path)")
        }
    }

    private func readPNG(_ url: URL) throws -> CGImage {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw SpikeError.message("cannot read image \(url.path)")
        }
        return image
    }
}
