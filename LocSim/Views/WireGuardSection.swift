import SwiftUI

/// Hands the tunnel to the WireGuard app; needed once.
struct WireGuardSection: View {
    @State private var file: URL?
    @State private var failure: String?

    private static let zh = Locale.preferredLanguages.first?.hasPrefix("zh") == true

    var body: some View {
        Section {
            if let file {
                ShareLink(item: file) {
                    HStack(spacing: 14) {
                        RowTile(symbol: "network", color: .blue).accessibilityHidden(true)
                        Text(verbatim: Self.zh ? "导出隧道到 WireGuard" : "Export Tunnel to WireGuard")
                    }
                }
                .foregroundStyle(.primary)
            }
        } header: {
            Text(verbatim: "WireGuard")
        } footer: {
            if let failure {
                Text(verbatim: failure).foregroundStyle(.red)
            } else {
                Text(verbatim: Self.zh
                    ? "只需导出一次：在共享菜单中选择 WireGuard，允许添加 VPN。以后修改定位前，先在 WireGuard 中连接 LocSim 隧道。文件含私钥，请勿发给他人。"
                    : "Needed once: choose WireGuard in the share sheet and allow the VPN. Before setting a location, connect the LocSim tunnel in WireGuard. The file holds a private key; do not send it to anyone.")
            }
        }
        .onAppear {
            do {
                file = try WireGuardLoopback.configurationFile()
                failure = nil
            } catch {
                failure = error.localizedDescription
            }
        }
    }
}
