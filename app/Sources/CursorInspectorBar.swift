import SwiftUI

struct CursorInspectorBar: View {
    @ObservedObject var controller: CursorController
    @Environment(\.locale) private var locale
    let item: ImportedCursor

    var body: some View {
        let _ = locale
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
                Picker(AuraL10n.shell("shell.role.assign_title"), selection: Binding<CursorRole?>(
                    get: { item.role },
                    set: { controller.rebindEntryRole(entryID: item.id, to: $0) }
                )) {
                    Text(AuraL10n.shell("shell.role.unassigned_default_arrow")).tag(Optional<CursorRole>.none)
                    Divider()
                    ForEach(CursorRole.systemApplicableRoles, id: \.self) { role in
                        Text(role.displayName).tag(Optional(role))
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: {
                AuraBadge(
                    text: item.role?.displayName ?? AuraL10n.shell("shell.inspector.assign_role_badge"),
                    tint: (item.role?.isSystemApplicable ?? true) ? AuraPalette.primaryAccent : AuraPalette.neutral
                )
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: false)
            .accessibilityLabel(
                AuraL10n.shell(
                    "shell.inspector.assign_role.a11y",
                    item.role?.displayName ?? AuraL10n.shell("shell.role.unassigned_default_arrow")
                )
            )
            .help(AuraL10n.shell("shell.inspector.assign_role.help"))

            if item.needsCalibration {
                Label(AuraL10n.shell("shell.inspector.hotspot_out_of_bounds"), systemImage: "exclamationmark.triangle.fill")
                    .font(.caption)
                    .foregroundStyle(AuraPalette.warning)
                    .fixedSize(horizontal: true, vertical: false)
                    .help(AuraL10n.shell("shell.inspector.hotspot_out_of_bounds.help"))
            } else {
                Label(AuraL10n.shell("shell.inspector.hotspot_valid"), systemImage: "checkmark.circle.fill")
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
                Text(
                    AuraL10n.shell(
                        "shell.common.dimensions_with_unit",
                        String(item.asset.width),
                        String(item.asset.height),
                        item.asset.isVector ? "pt" : "px"
                    )
                )
                Text("·").accessibilityHidden(true)
                Text(
                    AuraL10n.shell(
                        "shell.inspector.hotspot_coords",
                        String(Int(item.hotspot.x)),
                        String(Int(item.hotspot.y))
                    )
                )
                Text("·").accessibilityHidden(true)
                Text(ByteCountFormatter.string(fromByteCount: Int64(item.byteCount), countStyle: .file))
                if let ani = item.asset.aniFile {
                    Text("·").accessibilityHidden(true)
                    let duration = ani.effectiveTotalDuration(speedMultiplier: item.animationSpeed)
                    Text(
                        ani.frameCount == 1
                            ? AuraL10n.shell("shell.inspector.ani_frames_duration.one", ani.frameCount, Double(duration))
                            : AuraL10n.shell("shell.inspector.ani_frames_duration.other", ani.frameCount, Double(duration))
                    )
                } else if let cur = item.asset.curFile, cur.images.count > 1 {
                    Text("·").accessibilityHidden(true)
                    Text(AuraL10n.shell("shell.inspector.cur_sizes_count", cur.images.count))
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
            Text(AuraL10n.shell("shell.inspector.logical_size"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            ForEach(SvgFile.presetLogicalSizes, id: \.self) { preset in
                Button(AuraL10n.shell("shell.common.pt_value", String(preset))) {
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
                Text(AuraL10n.shell("shell.common.pt_value", String(currentSize)))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .controlSize(.small)
            .help(
                AuraL10n.shell(
                    "shell.inspector.logical_size.help",
                    String(SvgFile.minLogicalSize),
                    String(SvgFile.maxLogicalSize)
                )
            )
            Spacer()
        }
    }

    private func aniSpeedRow(currentSpeed: Double) -> some View {
        HStack(spacing: AuraSpacing.sm) {
            Text(AuraL10n.shell("shell.inspector.playback_speed"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            ForEach(AniFile.speedPresets, id: \.self) { preset in
                let label = preset.truncatingRemainder(dividingBy: 1) == 0
                    ? AuraL10n.shell("shell.common.scale_multiplier", Double(preset))
                    : AuraL10n.shell("shell.common.speed_multiplier_compact", Double(preset))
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
        ViewThatFits(in: .horizontal) {
            visualEffectRowContent(current: current, compactMenus: false)
            visualEffectRowContent(current: current, compactMenus: true)
            ScrollView(.horizontal, showsIndicators: false) {
                visualEffectRowContent(current: current, compactMenus: true)
            }
        }
    }

    private func visualEffectRowContent(current: CursorVisualEffect, compactMenus: Bool) -> some View {
        HStack(spacing: AuraSpacing.xs + 2) {
            Text(AuraL10n.shell("shell.inspector.appearance_tint"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)

            Button(AuraL10n.shell("shell.inspector.tint_original")) {
                var next = current
                next.tintHex = nil
                controller.updateVisualEffect(next)
            }
            .font(.caption)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .controlSize(.small)
            .auraGlassButtonStyle(prominent: current.tintHex == nil)

            HStack(spacing: AuraSpacing.xs) {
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
                            .frame(width: 18, height: 18)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(
                        isSelected
                            ? AuraL10n.shell("shell.inspector.tint_swatch.a11y_selected", preset.name)
                            : AuraL10n.shell("shell.inspector.tint_swatch.a11y", preset.name)
                    )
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
                Text(AuraL10n.shell("shell.inspector.soft_shadow"))
                    .font(.caption)
                    .lineLimit(1)
            }
            .toggleStyle(.button)
            .fixedSize(horizontal: true, vertical: false)
            .controlSize(.small)
            .auraGlassButtonStyle(prominent: current.hasShadow)
            .help(AuraL10n.shell("shell.inspector.soft_shadow.help"))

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
                if compactMenus {
                    Image(systemName: "paintpalette")
                        .font(.caption)
                } else {
                    Label(AuraL10n.shell("shell.inspector.style_presets"), systemImage: "paintpalette")
                        .font(.caption)
                        .lineLimit(1)
                }
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel(AuraL10n.shell("shell.inspector.style_presets"))
            .help(AuraL10n.shell("shell.inspector.style_presets.help"))

            let currentEntry = controller.library.entry(id: item.id)
            let packGroup = controller.packGroupEntries(for: item.id)
            let baselineAppliedCount = controller.hasActiveAppRuleOverride
                ? controller.baselineEntriesByRole.count
                : controller.appliedEntryIDsByRole.count
            if packGroup.count >= 2 || baselineAppliedCount > 0 || controller.lastBatchVisualEffectUndoSnapshot != nil {
                Menu {
                    if let packID = currentEntry?.packID, packGroup.count >= 2 {
                        Button(AuraL10n.shell("shell.inspector.batch.apply_to_pack", packGroup.count)) {
                            controller.applyVisualEffect(current, toPackID: packID, schemeName: currentEntry?.schemeName)
                        }
                    }
                    if baselineAppliedCount > 0 {
                        let applyTitle = baselineAppliedCount == 1
                            ? AuraL10n.shell("shell.inspector.batch.apply_to_applied.one", baselineAppliedCount)
                            : AuraL10n.shell("shell.inspector.batch.apply_to_applied.other", baselineAppliedCount)
                        Button(applyTitle) {
                            controller.applyVisualEffectToAllAppliedRoles(current)
                        }
                    }
                    if packGroup.count >= 2 || baselineAppliedCount > 0 {
                        Divider()
                    }
                    if let packID = currentEntry?.packID, packGroup.count >= 2 {
                        Button(AuraL10n.shell("shell.inspector.batch.reset_pack")) {
                            controller.applyVisualEffect(.none, toPackID: packID, schemeName: currentEntry?.schemeName)
                        }
                    }
                    if baselineAppliedCount > 0 {
                        Button(AuraL10n.shell("shell.inspector.batch.reset_applied")) {
                            controller.applyVisualEffectToAllAppliedRoles(.none)
                        }
                    }
                    if controller.lastBatchVisualEffectUndoSnapshot != nil {
                        Divider()
                        Button(AuraL10n.shell("shell.inspector.batch.undo")) {
                            controller.undoLastBatchVisualEffect()
                        }
                    }
                } label: {
                    if compactMenus {
                        Image(systemName: "square.stack.3d.down.right")
                            .font(.caption)
                    } else {
                        Label(AuraL10n.shell("shell.inspector.batch_menu"), systemImage: "square.stack.3d.down.right")
                            .font(.caption)
                            .lineLimit(1)
                    }
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .accessibilityLabel(AuraL10n.shell("shell.inspector.batch_menu"))
                .help(AuraL10n.shell("shell.inspector.batch_menu.help"))
            }

            Spacer(minLength: 0)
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
                Label(AuraL10n.shell("shell.inspector.not_applicable_macos"), systemImage: "tray.full.fill")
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
                    Button(AuraL10n.shell("shell.inspector.apply_pack_all", packCoreEntriesCount)) {
                        controller.applyPackCoreRoles()
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .auraGlassButtonStyle(prominent: false)
                }

                if item.isApplicableInMVP {
                    Button(AuraL10n.shell("shell.inspector.export_cape")) {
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
                            Button(AuraL10n.shell("shell.inspector.apply_pack_all_menu", packCoreEntriesCount)) {
                                controller.applyPackCoreRoles()
                            }
                        }
                        if item.isApplicableInMVP {
                            Button(AuraL10n.shell("shell.inspector.export_cape")) {
                                controller.presentExportCapePanelForCurrentPack()
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize(horizontal: true, vertical: false)
                    .accessibilityLabel(AuraL10n.shell("shell.inspector.more_actions.a11y"))
                    .help(AuraL10n.shell("shell.inspector.more_actions.help"))
                }

                primaryActionButtons(targetRole: targetRole, canApply: canApply)
            }
        }
    }

    @ViewBuilder
    private func primaryActionButtons(targetRole: CursorRole, canApply: Bool) -> some View {
        if item.needsCalibration {
            Button(AuraL10n.shell("shell.action.calibrate_hotspot")) {
                controller.isCalibrating = true
            }
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: true)

            Button(AuraL10n.shell("shell.inspector.apply_anyway_centered")) {
                controller.apply()
            }
            .disabled(!canApply)
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: false)
            .help(AuraL10n.shell("shell.inspector.apply_anyway_centered.help"))
        } else {
            Button(AuraL10n.shell("shell.action.calibrate_hotspot")) {
                controller.isCalibrating = true
            }
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: false)

            Button(controller.isCurrentItemApplied ? AuraL10n.shell("shell.inspector.reapply") : targetRole.applyActionTitle) {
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
            Button(
                controller.appliedRolesOrdered.count > 1
                    ? AuraL10n.shell("shell.action.restore_all_cursors")
                    : AuraL10n.shell("shell.action.restore_system_cursor")
            ) {
                controller.restore()
            }
            .fixedSize(horizontal: true, vertical: false)
            .auraGlassButtonStyle(prominent: false)
        }
    }

    @ViewBuilder
    private func aniNotices(_ ani: AniFile) -> some View {
        let notes: [String] = [
            ani.usesFallbackRate ? AuraL10n.shell("shell.inspector.ani.fallback_rate") : nil,
            ani.hotspotsDiffer ? AuraL10n.shell("shell.inspector.ani.hotspots_differ") : nil,
            ani.hasMixedSizes ? AuraL10n.shell("shell.inspector.ani.mixed_sizes") : nil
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
