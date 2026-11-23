import AuraCursorCore
import CoreGraphics
import Darwin
import Foundation

func option(_ flag: String, in args: [String]) -> String? {
    guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
    return args[index + 1]
}

func flag(_ name: String, in args: [String]) -> Bool {
    args.contains(name)
}

func parseHotspot(_ value: String) -> CGPoint? {
    let parts = value.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
    guard parts.count == 2 else { return nil }
    return CGPoint(x: parts[0], y: parts[1])
}

func parseKeys(_ args: [String]) -> [String] {
    guard let raw = option("--keys", in: args) else { return CursorEngine.defaultKeys }
    return raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
}

func printUsage() -> Never {
    print("""
    aura-spike — AuraCursor CGS feasibility probe

    Usage:
      aura-spike status [--keys Arrow,IBeam]
      aura-spike snapshot --out DIR [--keys ...]
      aura-spike apply --image PATH --hotspot X,Y [--key NAME] [--hold SECONDS] [--keep]
      aura-spike apply-ani --file PATH [--hotspot X,Y] [--key NAME] [--hold SECONDS] [--keep] [--hidpi]
      aura-spike inspect --file PATH [--preview PATH] [--sheet PATH]
      aura-spike selftest [--key NAME] [--size PX] [--hotspot X,Y] [--hold SECONDS] [--keep]
      aura-spike restore --snapshot DIR [--keys ...]
      aura-spike remove --key NAME
      aura-spike show-cursor --id N

    Defaults:
      --key     com.apple.coregraphics.Arrow
      --keys    Arrow, ArrowS, IBeam, IBeamS

    Safety:
      apply snapshots the target key before registering. If no snapshot can be
      read back, it refuses to apply. Use a VM or a test account.
    """)
    exit(2)
}

func run() throws {
    let args = Array(CommandLine.arguments.dropFirst())
    guard let command = args.first else { printUsage() }
    let engine = CursorEngine()

    switch command {
    case "status":
        engine.printStatus(keys: parseKeys(args))

    case "snapshot":
        guard let out = option("--out", in: args) else {
            print("error: snapshot requires --out DIR")
            exit(2)
        }
        try engine.snapshot(keys: parseKeys(args), to: URL(fileURLWithPath: out))

    case "apply":
        guard let imagePath = option("--image", in: args),
              let hotspotValue = option("--hotspot", in: args),
              let hotspot = parseHotspot(hotspotValue) else {
            print("error: apply requires --image PATH --hotspot X,Y")
            exit(2)
        }
        let key = option("--key", in: args) ?? "com.apple.coregraphics.Arrow"
        let hold = Int(option("--hold", in: args) ?? "0") ?? 0
        _ = try engine.apply(
            key: key,
            imageURL: URL(fileURLWithPath: imagePath),
            hotspot: hotspot,
            keep: flag("--keep", in: args),
            hold: hold
        )

    case "inspect":
        guard let filePath = option("--file", in: args) else {
            print("error: inspect requires --file PATH")
            exit(2)
        }
        let url = URL(fileURLWithPath: filePath)
        let data = try Data(contentsOf: url)
        if AniParser.looksLikeANI(data) {
            let file = try AniParser.parse(data)
            print("file: \(url.lastPathComponent) (\(data.count) bytes, ANI)")
            for (index, frame) in file.frames.enumerated() {
                print(
                    "frame \(index): \(frame.width)x\(frame.height) " +
                    "hotspot=(\(Int(frame.hotspot.x)),\(Int(frame.hotspot.y))) " +
                    "fromFile=\(frame.hotspotFromFile) " +
                    "delay=\(String(format: "%.1f", frame.delay * 1000))ms"
                )
            }
            print("sequence: \(file.sequence.map(String.init).joined(separator: ","))")
            print(
                "rates: \(file.rateJiffies.map(String.init).joined(separator: ",")) " +
                "defaultRate=\(file.usesDefaultRate) fallbackRate=\(file.usesFallbackRate)"
            )
            print(
                "effective hotspot: (\(Int(file.hotspot.x)),\(Int(file.hotspot.y))) " +
                "calibration=\(file.needsCalibration) " +
                "hotspotsDiffer=\(file.hotspotsDiffer) mixedSizes=\(file.hasMixedSizes)"
            )
            if let previewPath = option("--preview", in: args) {
                let previewURL = URL(fileURLWithPath: previewPath)
                try engine.writePNG(file.frames[0].image, to: previewURL)
                print("preview: \(previewURL.path)")
            }
            if let sheetPath = option("--sheet", in: args) {
                let sheet = try file.makeSpriteSheet()
                let sheetURL = URL(fileURLWithPath: sheetPath)
                try engine.writePNG(sheet.image, to: sheetURL)
                print(
                    "sheet: \(sheetURL.path) " +
                    "\(sheet.image.width)x\(sheet.image.height) " +
                    "frames=\(sheet.frameCount) " +
                    "duration=\(String(format: "%.3f", sheet.frameDuration))s"
                )
            }
            return
        }

        let file = try CurParser.parse(data)
        print("file: \(url.lastPathComponent) (\(data.count) bytes)")
        for (index, image) in file.images.enumerated() {
            print(
                "image \(index): \(image.width)x\(image.height) \(image.bitsPerPixel)bpp " +
                "hotspot=(\(Int(image.hotspot.x)),\(Int(image.hotspot.y))) " +
                "calibration=\(image.needsCalibration)"
            )
        }
        print(
            "primary: \(file.primary.width)x\(file.primary.height) " +
            "hotspot=(\(Int(file.primary.hotspot.x)),\(Int(file.primary.hotspot.y)))"
        )
        if let previewPath = option("--preview", in: args) {
            let previewURL = URL(fileURLWithPath: previewPath)
            try engine.writePNG(file.primary.image, to: previewURL)
            print("preview: \(previewURL.path)")
        }

    case "apply-ani":
        guard let filePath = option("--file", in: args) else {
            print("error: apply-ani requires --file PATH")
            exit(2)
        }
        let data = try Data(contentsOf: URL(fileURLWithPath: filePath))
        let file = try AniParser.parse(data)
        let sheet = try file.makeSpriteSheet()
        let hotspot = option("--hotspot", in: args).flatMap(parseHotspot) ?? file.hotspot
        let key = option("--key", in: args) ?? "com.apple.coregraphics.Arrow"
        let hold = Int(option("--hold", in: args) ?? "0") ?? 0
        let extras = flag("--hidpi", in: args)
            ? [engine.scaled(sheet.image, factor: 2)].compactMap { $0 }
            : []
        _ = try engine.apply(
            key: key,
            spriteSheet: sheet.image,
            size: CGSize(width: file.width, height: file.height),
            hotspot: hotspot,
            frameCount: UInt(sheet.frameCount),
            frameDuration: sheet.frameDuration,
            additionalSheets: extras,
            keep: flag("--keep", in: args),
            hold: hold
        )
        print(
            "applied sheet \(sheet.image.width)x\(sheet.image.height), " +
            "frames=\(sheet.frameCount), duration=\(String(format: "%.3f", sheet.frameDuration))s"
        )

    case "selftest":
        let key = option("--key", in: args) ?? "com.apple.coregraphics.Arrow"
        let size = Int(option("--size", in: args) ?? "64") ?? 64
        let hotspot = option("--hotspot", in: args).flatMap(parseHotspot) ?? .zero
        let hold = Int(option("--hold", in: args) ?? "0") ?? 0
        _ = try engine.applyTest(
            key: key,
            size: size,
            hotspot: hotspot,
            keep: flag("--keep", in: args),
            hold: hold
        )

    case "restore":
        guard let snapshotPath = option("--snapshot", in: args) else {
            print("error: restore requires --snapshot DIR")
            exit(2)
        }
        try engine.restore(
            keys: parseKeys(args),
            from: URL(fileURLWithPath: snapshotPath)
        )

    case "show-cursor":
        guard let id = option("--id", in: args).flatMap(Int32.init) else {
            print("error: show-cursor requires --id N")
            exit(2)
        }
        engine.showSystemCursor(id: id)

    case "remove":
        guard let key = option("--key", in: args) else {
            print("error: remove requires --key NAME")
            exit(2)
        }
        try engine.remove(key: key)

    case "--help", "-h", "help":
        printUsage()

    default:
        print("error: unknown command \(command)")
        printUsage()
    }
}

do {
    try run()
} catch {
    let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
    FileHandle.standardError.write(Data("error: \(message)\n".utf8))
    exit(1)
}
