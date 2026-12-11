import SwiftUI

struct RouterFormView: View {
    let existingProfile: ManagedRouterProfile?
    let availableKeyIDs: [String]
    let onSave: (ManagedRouterProfile) -> Void

    @Environment(\.dismiss) private var dismiss

    @State private var name: String = ""
    @State private var roleSubtitle: String = "OpenWrt Router"
    @State private var sshUsername: String = "root"
    @State private var sshKeyID: String = "mt_media_ed25519"
    @State private var lanHost: String = "192.168.199.1"
    @State private var lanPort: String = "22"
    @State private var vpnHost: String = ""
    @State private var vpnPort: String = "22"
    @State private var luciURLString: String = ""
    @State private var routePolicy: RouteSelectionPolicy = .autoPreferLAN

    var body: some View {
        NavigationStack {
            Form {
                Section("Thông tin Router") {
                    TextField("Tên router (vd: MT_MEDIA)", text: $name)
                    TextField("Mô tả (vd: x86 Router & Server)", text: $roleSubtitle)
                    Picker("Chế độ chọn đường", selection: $routePolicy) {
                        ForEach(RouteSelectionPolicy.allCases) { p in
                            Text(p.title).tag(p)
                        }
                    }
                }

                Section("Đường kết nối LAN") {
                    TextField("IP LAN (vd: 192.168.199.1)", text: $lanHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Cổng SSH LAN", text: $lanPort)
                        .keyboardType(.numberPad)
                }

                Section("Đường kết nối Từ xa / VPN / Tailscale") {
                    TextField("Host / IP VPN (vd: rtmp.vn hoặc 100.64.x.x)", text: $vpnHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Cổng SSH VPN", text: $vpnPort)
                        .keyboardType(.numberPad)
                }

                Section("Xác thực SSH & LuCI Web") {
                    TextField("Tài khoản SSH", text: $sshUsername)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if !availableKeyIDs.isEmpty {
                        Picker("Khóa SSH đã tạo", selection: $sshKeyID) {
                            ForEach(availableKeyIDs, id: \.self) { id in
                                Text(id).tag(id)
                            }
                        }
                    }
                    TextField("Mã khóa Keychain (Key ID)", text: $sshKeyID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Địa chỉ LuCI Web (tùy chọn)", text: $luciURLString)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(existingProfile == nil ? "Thêm Router" : "Sửa Router")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("LÆ°u") {
                        saveAndClose()
                    }
                    .fontWeight(.semibold)
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let p = existingProfile {
                    name = p.name
                    roleSubtitle = p.roleSubtitle
                    sshUsername = p.sshUsername
                    sshKeyID = p.sshKeyID
                    lanHost = p.lanEndpoint?.host ?? ""
                    lanPort = String(p.lanEndpoint?.sshPort ?? 22)
                    vpnHost = p.vpnEndpoint?.host ?? ""
                    vpnPort = String(p.vpnEndpoint?.sshPort ?? 22)
                    luciURLString = p.luciURLString ?? ""
                    routePolicy = p.routePolicy
                }
            }
        }
    }

    private func saveAndClose() {
        let cleanLAN = lanHost.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanVPN = vpnHost.trimmingCharacters(in: .whitespacesAndNewlines)

        let lanEP: RouterEndpointCandidate? = cleanLAN.isEmpty ? nil : RouterEndpointCandidate(
            label: "LAN",
            isLAN: true,
            host: cleanLAN,
            sshPort: Int(lanPort) ?? 22,
            ubusURL: URL(string: "http://\(cleanLAN)/ubus")
        )

        let vpnEP: RouterEndpointCandidate? = cleanVPN.isEmpty ? nil : RouterEndpointCandidate(
            label: "VPN",
            isLAN: false,
            host: cleanVPN,
            sshPort: Int(vpnPort) ?? 22,
            ubusURL: URL(string: "http://\(cleanVPN)/ubus")
        )

        let profile = ManagedRouterProfile(
            id: existingProfile?.id ?? UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            roleSubtitle: roleSubtitle.trimmingCharacters(in: .whitespacesAndNewlines),
            sshUsername: sshUsername.trimmingCharacters(in: .whitespacesAndNewlines),
            sshKeyID: sshKeyID.trimmingCharacters(in: .whitespacesAndNewlines),
            ubusUsername: existingProfile?.ubusUsername,
            ubusPassword: existingProfile?.ubusPassword,
            lanEndpoint: lanEP,
            vpnEndpoint: vpnEP,
            luciURLString: luciURLString.trimmingCharacters(in: .whitespacesAndNewlines),
            routePolicy: routePolicy
        )
        onSave(profile)
        dismiss()
    }
}
