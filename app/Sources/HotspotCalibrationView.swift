import AppKit
import SwiftUI

struct HotspotCalibrationView: View {
    let image: CGImage
    let width: Int
    let height: Int
    let onSave: (CGPoint) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var hotspot: CGPoint

    init(
        image: CGImage,
        width: Int,
        height: Int,
        initialHotspot: CGPoint,
        onSave: @escaping (CGPoint) -> Void
    ) {
        self.image = image
        self.width = width
        self.height = height
        self.onSave = onSave
        _hotspot = State(initialValue: initialHotspot)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("校准热点")
                .font(.title2.bold())
            Text("点击图像，选择实际点击位置。热点决定光标尖端的落点，坐标从左上角开始。")
                .font(.callout)
                .foregroundStyle(.secondary)

            GeometryReader { geometry in
                let scale = min(
                    geometry.size.width / CGFloat(width),
                    geometry.size.height / CGFloat(height)
                )
                let imageSize = CGSize(
                    width: CGFloat(width) * scale,
                    height: CGFloat(height) * scale
                )
                let origin = CGPoint(
                    x: (geometry.size.width - imageSize.width) / 2,
                    y: (geometry.size.height - imageSize.height) / 2
                )

                ZStack(alignment: .topLeading) {
                    Color(nsColor: .controlBackgroundColor)
                    Image(nsImage: NSImage(
                        cgImage: image,
                        size: NSSize(width: width, height: height)
                    ))
                    .resizable()
                    .interpolation(.none)
                    .frame(width: imageSize.width, height: imageSize.height)
                    .offset(x: origin.x, y: origin.y)

                    crosshair
                        .position(
                            x: origin.x + (hotspot.x + 0.5) * scale,
                            y: origin.y + (hotspot.y + 0.5) * scale
                        )
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let x = (value.location.x - origin.x) / scale
                            let y = (value.location.y - origin.y) / scale
                            hotspot = CGPoint(
                                x: min(max(0, Int(x)), width - 1),
                                y: min(max(0, Int(y)), height - 1)
                            )
                        }
                )
            }
            .frame(height: 320)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(Color.secondary.opacity(0.3))
            )

            Text("热点 (\(Int(hotspot.x)), \(Int(hotspot.y))) / \(width) × \(height)")
                .font(.callout.monospacedDigit())

            HStack {
                Spacer()
                Button("取消") {
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("保存热点") {
                    onSave(hotspot)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 520)
    }

    private var crosshair: some View {
        ZStack {
            Circle()
                .fill(Color.red)
                .frame(width: 6, height: 6)
            Rectangle()
                .fill(Color.red)
                .frame(width: 1.5, height: 24)
            Rectangle()
                .fill(Color.red)
                .frame(width: 24, height: 1.5)
        }
        .shadow(color: .black.opacity(0.6), radius: 1)
        .allowsHitTesting(false)
    }
}
