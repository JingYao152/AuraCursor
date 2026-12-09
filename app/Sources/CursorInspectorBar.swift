import SwiftUI

struct CursorInspectorBar: View {
    @ObservedObject var controller: CursorController
    let item: ImportedCursor

    var body: some View {
        let targetRole = item.targetRole
        let canApply = item.isApplicableInMVP && controller.canApply(role: targetRole)
        let packCoreEntries = controller.corePackEntries(for: item).filter { controller.canApply(role: $0.role) }
        let roleNotice = controller.capabilityNotice(for: targetRole)

        VStack(alignment: .leading, spacing: AuraSpacing.sm) {
            metadataRow
            if let currentSize = item.asset.svgLogicalSize {
                svgLogicalSizeRow(currentSize: currentSize)
            }
            if item.asset.aniFile != nil {
                aniSpeedRow(currentSpeed: item.animationSpeed)
            }
            visualEffectRow(current: item.visualEffect)
            actionRow(
                targetRole: targetRole,
                canApply: canApply,
                packCoreEntriesCount: packCoreEntries.count,
                roleNotice: roleNotice
            )
        }
        .padding(AuraSpacing.md)
        .auraGlassCard(cornerRadius: AuraRadius.md, style: .regular)
    }

    private var metadataRow: some View {
        HStack(spacing: AuraSpacing.sm) {
            Text(item.displayName)
                .font(.headline)
                .lineLimit(1)
                .truncationMode(.middle)

            Menu {
                Picker("指定系统角色", selection: Binding<CursorRole?>(
                    get: { item.role },
                    set: { controller.rebindEntryRole(entryID: item.id, to: $0) }
                )) {
                    Text("未指定（默认箭头）").tag(Optional<CursorRole>.none)
                    Divider()
                    ForEach(CursorRole.systemApplicableRoles, id: \.self) { role in
                        Text(role.displayName).tag(Optional(role))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                AuraBadge(
                    text: item.role?.displayName ?? "指定角色",
                    tint: (item.role?.isSystemApplicable ?? true) ? AuraPalette.primaryAccent : AuraPalette.neutral
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel("指定系统角色，当前：\(item.role?.displayName ?? "未指定（默认箭头）")")
            .help("点击可将此光标重新指派为 13 个原生 macOS 角色之一")

            if item.needsCalibration {
                Label("热点越界，暂用中心", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AuraPalette.warning)
                    .fixedSize(horizontal: true, vertical: false)
            } else {
                Label("热点有效", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(AuraPalette.success)
                    .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: AuraSpacing.sm)

            if let badge = item.asset.multiScaleBadge {
                AuraBadge(
                    text: badge,
                    tint: item.asset.isVector ? AuraPalette.vectorAccent : AuraPalette.primaryAccent
                )
            }

            HStack(spacing: AuraSpacing.xs + 2) {
                Text("\(item.asset.width)×\(item.asset.height) \(item.asset.isVector ? "pt" : "px")")
                Text("·").accessibilityHidden(true)
                Text("热点 (\(Int(item.hotspot.x)), \(Int(item.hotspot.y)))")
                Text("·").accessibilityHidden(true)
                Text(ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file))
                if let ani = item.asset.aniFile {
                    Text("·").accessibilityHidden(true)
                    let duration = ani.effectiveTotalDuration(speedMultiplier: item.animationSpeed)
                    Text("\(ani.frameCount) 帧 / \(String(format: "%.2f", duration))s")
                } else if let cur = item.asset.curFile, cur.images.count > 1 {
                    Text("·").accessibilityHidden(true)
                    Text("\(cur.images.count) 尺寸")
                }
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
            .layoutPriority(-1)
            .accessibilityElement(children: .combine)
        }
    }

    private func svgLogicalSizeRow(currentSize: Int) -> some View {
        HStack(spacing: AuraSpacing.sm) {
            Text("逻辑尺寸")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(SvgFile.presetLogicalSizes, id: \.self) { preset in
                Button("\(preset) pt") {
                    controller.updateLogicalSize(preset)
                }
                .font(.caption.monospacedDigit())
                .controlSize(.small)
                .auraGlassButtonStyle(prominent: currentSize == preset)
            }
            Stepper(
                value: Binding(
                    get: { currentSize },
                    set: { controller.updateLogicalSize($0) }
                ),
                in: SvgFile.minLogicalSize...SvgFile.maxLogicalSize,
                step: 2
            ) {
                Text("\(currentSize) pt")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .controlSize(.small)
            .help("在 \(SvgFile.minLogicalSize)–\(SvgFile.maxLogicalSize) pt 范围内自定义矢量光标逻辑尺寸")
            Spacer()
        }
    }

    private func aniSpeedRow(currentSpeed: Double) -> some View {
        HStack(spacing: AuraSpacing.sm) {
            Text("播放倍速")
                .font(.caption)
                .foregroundStyle(.secondary)
            ForEach(AniFile.speedPresets, id: \.self) { preset in
                let label = preset.truncatingRemainder(dividingBy: 1) == 0
                    ? String(format: "%.1f×", preset)
                    : String(format: "%.2g×", preset)
                Button(label) {
                    controller.updateAnimationSpeed(preset)
                }
                .font(.caption.monospacedDigit())
                .controlSize(.small)
                .auraGlassButtonStyle(prominent: abs(currentSpeed - preset) < 0.01)
            }
            Spacer()
        }
    }

    private func visualEffectRow(current: CursorVisualEffect) -> some View {
        HStack(spacing: AuraSpacing.sm) {
            Text("外观着色")
                .font(.caption)
                .foregroundStyle(.secondary)

            Button("原色") {
                var next = current
                next.tintHex = nil
                controller.updateVisualEffect(next)
            }
            .font(.caption)
            .controlSize(.small)
            .auraGlassButtonStyle(prominent: current.tintHex == nil)

            HStack(spacing: AuraSpacing.xs + 2) {
                ForEach(CursorVisualEffect.tintPresets) { preset in
                    let isSelected = current.tintHex == preset.hex
                    let swatchColor: Color = {
                        if let rgb = CursorVisualEffect.parseRGB(preset.hex) {
                            return Color(red: rgb.r, green: rgb.g, blue: rgb.b)
                        }
                        return AuraPalette.primaryAccent
                    }()
                    Button {
                        var next = current
                        next.tintHex = isSelected ? nil : preset.hex
                        controller.updateVisualEffect(next)
                    } label: {
                        Circle()
                            .fill(swatchColor)
                            .frame(width: 14, height: 14)
                            .overlay(
                                Circle()
                                    .strokeBorder(
                                        isSelected ? AuraPalette.primaryAccent : Color.primary.opacity(0.25),
                                        lineWidth: isSelected ? 2 : 1
                                    )
                            )
                            .frame(width: 20, height: 20)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("着色：\(preset.name)\(isSelected ? "（已选中）" : "")")
                    .help(preset.name)
                }
            }

            Divider()
                .frame(height: 14)

            Toggle(isOn: Binding(
                get: { current.hasShadow },
                set: { enabled in
                    var next = current
                    next.shadowOpacity = enabled ? CursorVisualEffect.defaultShadowOpacity : 0.0
                    controller.updateVisualEffect(next)
                }
            )) {
                Text("柔和阴影")
                    .font(.caption)
            }
            .toggleStyle(.button)
            .controlSize(.small)
            .auraGlassButtonStyle(prominent: current.hasShadow)

            Divider()
                .frame(height: 14)

            Menu {
                ForEach(CursorVisualEffect.stylePresets) { preset in
                    Button {
                        controller.updateVisualEffect(preset.effect)
                    } label: {
                        HStack {
                            Text(preset.name)
                            if current == preset.effect {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                Label("风格预设", systemImage: "paintpalette")
                    .font(.caption)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("套用完整风格预设到当前选中光标")

            let currentEntry = controller.library.entry(id: item.id)
            let packGroup = controller.packGroupEntries(for: item.id)
            let baselineAppliedCount = controller.hasActiveAppRuleOverride
                ? controller.baselineEntriesByRole.count
                : controller.appliedEntryIDsByRole.count
            if packGroup.count >= 2 || baselineAppliedCount > 0 || controller.lastBatchVisualEffectUndoSnapshot != nil {
                Menu {
                    if let packID = currentEntry?.packID, packGroup.count >= 2 {
                        Button("应用当前效果到整套指针包（\(packGroup.count) 项）") {
                            controller.applyVisualEffect(current, toPackID: packID, schemeName: currentEntry?.schemeName)
                        }
                    }
                    if baselineAppliedCount > 0 {
                        Button("应用当前效果到全部已应用角色（\(baselineAppliedCount) 项）") {
                            controller.applyVisualEffectToAllAppliedRoles(current)
                        }
                    }
                    if packGroup.count >= 2 || baselineAppliedCount > 0 {
                        Divider()
                    }
                    if let packID = currentEntry?.packID, packGroup.count >= 2 {
                        Button("整套指针包还原原色") {
                            controller.applyVisualEffect(.none, toPackID: packID, schemeName: currentEntry?.schemeName)
                        }
                    }
                    if baselineAppliedCount > 0 {
                        Button("全部已应用角色还原原色") {
                            controller.applyVisualEffectToAllAppliedRoles(.none)
                        }
                    }
                    if controller.lastBatchVisualEffectUndoSnapshot != nil {
                        Divider()
                        Button("撤销上次批量调色") {
                            controller.undoLastBatchVisualEffect()
                        }
                    }
                } label: {
                    Label("批量应用", systemImage: "square.stack.3d.down.right")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .help("将当前视觉效果批量应用到整套指针包或全部已应用系统角色")
            }

            Spacer()
        }
    }

    private func actionRow(
        targetRole: CursorRole,
        canApply: Bool,
        packCoreEntriesCount: Int,
        roleNotice: String?
    ) -> some View {
        HStack(spacing: AuraSpacing.sm) {
            if !item.isApplicableInMVP {
                Label("macOS 无对应系统光标（已保存，可试玩与校准）", systemImage: "tray.full.fill")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else if let roleNotice {
                Label(roleNotice, systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AuraPalette.warning)
                    .lineLimit(1)
                    .truncationMode(.tail)
            } else if let ani = item.asset.aniFile {
                aniNotices(ani)
            }

            Spacer(minLength: AuraSpacing.xs)

            ViewThatFits(in: .horizontal) {
                expandedButtonsRow(
                    targetRole: targetRole,
                    canApply: canApply,
                    packCoreEntriesCount: packCoreEntriesCount
                )
                compactButtonsRow(
                    targetRole: targetRole,
                    canApply: canApply,
                    packCoreEntriesCount: packCoreEntriesCount
                )
            }
        }
    }

    private func expandedButtonsRow(
        targetRole: CursorRole,
        canApply: Bool,
        packCoreEntriesCount: Int
    ) -> some View {
        AuraGlassContainer(spacing: AuraSpacing.sm) {
            HStack(spacing: AuraSpacing.sm) {
                if packCoreEntriesCount >= 2 && controller.healthState.canApply {
                    Button("应用本包全部角色（\(packCoreEntriesCount)）") {
                        controller.applyPackCoreRoles()
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .auraGlassButtonStyle(prominent: false)
                }

                if item.isApplicableInMVP {
                    Button("导出 .cape…") {
                        controller.presentExportCapePanelForCurrentPack()
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .auraGlassButtonStyle(prominent: false)
                }

                primaryActionButtons(targetRole: targetRole, canApply: canApply)
            }
        }
    }

    private func compactButtonsRow(
        targetRole: CursorRole,
        canApply: Bool,
        packCoreEntriesCount: Int
    ) -> some View {
        let hasOverflowActions = (packCoreEntriesCount >= 2 && controller.healthState.canApply) || item.isApplicableInMVP
        return AuraGlassContainer(spacing: AuraSpacing.sm) {
            HStack(spacing: AuraSpacing.sm) {
                if hasOverflowActions {
                    Menu {
                        if packCoreEntriesCount >= 2 && controller.healthState.canApply {
                            Button("应用本包全部角色（\(packCoreEntriesCount)）") {
                                controller.applyPackCoreRoles()
                            }
                        }
                        if item.isApplicableInMVP {
                            Button("导出 .cape…") {
                                controller.presentExportCapePanelForCurrentPack()
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel("更多光标操作")
                    .help("整包应用与导出 .cape")
                }

                primaryActionButtons(targetRole: targetRole, canApply: canApply)
            }
        }
    }

    @ViewBuilder
    private func primaryActionButtons(targetRole: CursorRole, canApply: Bool) -> some View {
        if item.needsCalibration {
            Button("校准热点…") {
                controller.isCalibrating = true
            }
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: true)

            Button("仍要应用（中心热点）") {
                controller.apply()
            }
            .disabled(!canApply)
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: false)
        } else {
            Button("校准热点…") {
                controller.isCalibrating = true
            }
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: false)

            Button(controller.isCurrentItemApplied ? "重新应用" : targetRole.applyActionTitle) {
                controller.apply()
            }
            .disabled(!canApply)
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: true)
        }

        if controller.isCurrentItemApplied {
            Button(targetRole.restoreActionTitle) {
                controller.restore(role: targetRole)
            }
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: false)
        } else if controller.hasAnyAppliedCursor {
            Button(controller.appliedRolesOrdered.count > 1 ? "恢复全部光标" : "恢复系统光标") {
                controller.restore()
            }
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: false)
        }
    }

    @ViewBuilder
    private func aniNotices(_ ani: AniFile) -> some View {
        let notes: [String] = [
            ani.usesFallbackRate ? "未带有效速率，按 100ms/帧" : nil,
            ani.hotspotsDiffer ? "各帧热点不一致，统一用首帧" : nil,
            ani.hasMixedSizes ? "各帧尺寸不一致，已对齐最大帧" : nil
        ].compactMap { $0 }

        if !notes.isEmpty {
            Text(notes.joined(separator: " · "))
                .font(.caption2)
                .foregroundStyle(AuraPalette.warning)
                .lineLimit(1)
                .truncationMode(.tail)
        }
    }
}
