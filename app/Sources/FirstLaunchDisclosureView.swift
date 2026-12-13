import SwiftUI

struct FirstLaunchDisclosureView: View {
    let isFirstLaunch: Bool
    let onAcknowledge: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.lg + 2) {
            AuraSheetHeader(
                title: "欢迎使用 AuraCursor",
                subtitle: "在开始前，请了解系统级光标替换的作用范围与恢复方式",
                icon: "cursorarrow.rays",
                iconTint: AuraPalette.primaryAccent
            )

            ViewThatFits(in: .vertical) {
                disclosureCard
                ScrollView(.vertical) {
                    disclosureCard
                }
                .frame(maxHeight: 460)
            }

            HStack {
                Text("可随时在工具栏“生命周期与安全”菜单中重新查看本说明或导出脱敏诊断包。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: AuraSpacing.md)
                Button(isFirstLaunch ? "我已了解，开始使用" : "关闭") {
                    onAcknowledge()
                }
                .keyboardShortcut(.defaultAction)
                .auraGlassButtonStyle(prominent: true)
            }
        }
        .padding(AuraSpacing.xl - 2)
        .frame(width: 540)
        .auraWindowGlassBackground()
    }

    private var disclosureCard: some View {
        VStack(alignment: .leading, spacing: AuraSpacing.md) {
            disclosureRow(
                icon: "cursorarrow.click.2",
                color: AuraPalette.primaryAccent,
                title: "系统级修改范围",
                body: "支持替换系统箭头、文本（I 型）、手型、等待、调整等 13 个原生 macOS 光标角色。拖入指针包、试玩与校准热点均不会自动修改系统光标，仅在你显式点击“应用”后生效。"
            )

            disclosureRow(
                icon: "arrow.uturn.backward.circle.fill",
                color: AuraPalette.success,
                title: "随时可恢复与异常最坏情况",
                body: "主窗口关闭后菜单栏常驻“恢复系统光标”入口；正常退出应用会自动还原系统默认光标；也可随时执行“恢复并移除”。若发生进程崩溃或强退，最迟下次重新登录会恢复系统默认，再次启动时也会自动还原且不静默重应用。"
            )

            disclosureRow(
                icon: "lock.shield.fill",
                color: AuraPalette.info,
                title: "完全本地离线与零敏感权限",
                body: "默认不发起任何网络请求，不上传光标文件，不修改你的原始指针文件；不要求关闭 SIP、无需 root，也无需辅助功能或输入监控权限。"
            )

            disclosureRow(
                icon: "exclamationmark.triangle.fill",
                color: AuraPalette.warning,
                title: "失败时的安全行为",
                body: "系统光标替换依赖 macOS 私有 CoreGraphics 接口，不同系统版本可能存在行为差异。若探测受限或任一步骤失败，应用将保持或回退为系统默认光标，不会留下空白光标。"
            )

            disclosureRow(
                icon: "display.2",
                color: AuraPalette.info,
                title: "录屏与多屏表现说明",
                body: "QuickTime 等系统截图与录屏工具合成动态光标时，可能显示为多帧拼接静图或回退为系统默认指针；跨不同 DPI 外接显示器时，指针尺寸由系统实时重采样。录屏、演示或外接投影前，建议先通过菜单栏或全局热键一键恢复系统默认光标，结束后再一键切回已保存方案。"
            )
        }
        .padding(AuraSpacing.md)
        .auraGlassCard(cornerRadius: AuraRadius.md, style: .subtle)
    }

    private func disclosureRow(icon: String, color: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: AuraSpacing.sm + 2) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(color)
                .frame(width: 22, alignment: .center)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
