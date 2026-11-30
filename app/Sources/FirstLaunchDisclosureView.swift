import SwiftUI

struct FirstLaunchDisclosureView: View {
    let isFirstLaunch: Bool
    let onAcknowledge: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.accentColor.opacity(0.14))
                        .frame(width: 44, height: 44)
                    Image(systemName: "cursorarrow.rays")
                        .font(.title2)
                        .foregroundStyle(Color.accentColor)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text("欢迎使用 AuraCursor")
                        .font(.title3.bold())
                    Text("在开始前，请了解系统级光标替换的作用范围与恢复方式")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 12) {
                disclosureRow(
                    icon: "cursorarrow.click.2",
                    color: .accentColor,
                    title: "系统级修改范围",
                    body: "公开 Beta 支持替换系统箭头、文本（I 型）与手型三个核心光标角色。拖入指针包、试玩与校准热点均不会自动修改系统光标，仅在你显式点击“应用”后生效。"
                )

                disclosureRow(
                    icon: "arrow.uturn.backward.circle.fill",
                    color: .green,
                    title: "随时可恢复与异常最坏情况",
                    body: "主窗口关闭后菜单栏常驻“恢复系统光标”入口；正常退出应用会自动还原系统默认光标；也可随时执行“恢复并移除”。若发生进程崩溃或强退，最迟下次重新登录会恢复系统默认，再次启动时也会自动还原且不静默重应用。"
                )

                disclosureRow(
                    icon: "lock.shield.fill",
                    color: .blue,
                    title: "完全本地离线与零敏感权限",
                    body: "默认不发起任何网络请求，不上传光标文件，不修改你的原始指针文件；不要求关闭 SIP、无需 root，也无需辅助功能或输入监控权限。"
                )

                disclosureRow(
                    icon: "exclamationmark.triangle.fill",
                    color: .orange,
                    title: "失败时的安全行为",
                    body: "系统光标替换依赖 macOS 私有 CoreGraphics 接口，不同系统版本可能存在行为差异。若探测受限或任一步骤失败，应用将保持或回退为系统默认光标，不会留下空白光标。"
                )
            }
            .padding(14)
            .auraGlassCard(cornerRadius: 14, style: .subtle)

            HStack {
                Text("可随时在工具栏“生命周期与安全”菜单中重新查看本说明或导出脱敏诊断包。")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 12)
                Button(isFirstLaunch ? "我已了解，开始使用" : "关闭") {
                    onAcknowledge()
                }
                .keyboardShortcut(.defaultAction)
                .auraGlassButtonStyle(prominent: true)
            }
        }
        .padding(22)
        .frame(width: 540)
        .auraWindowGlassBackground()
    }

    private func disclosureRow(icon: String, color: Color, title: String, body: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.body)
                .foregroundStyle(color)
                .frame(width: 22, alignment: .center)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.callout.weight(.semibold))
                Text(body)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
