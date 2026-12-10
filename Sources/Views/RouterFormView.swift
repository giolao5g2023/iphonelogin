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
                Section("ThÃ´ng tin Router") {
                    TextField("TÃªn router (vd: MT_MEDIA)", text: $name)
                    TextField("MÃ´ táº£ (vd: x86 Router & Server)", text: $roleSubtitle)
                    Picker("Cháº¿ Ä‘á»™ chá»n Ä‘Æ°á»ng", selection: $routePolicy) {
                        ForEach(RouteSelectionPolicy.allCases) { p in
                            Text(p.rawValue).tag(p)
                        }
                    }
                }

                Section("ÄÆ°á»ng káº¿t ná»‘i LAN") {
                    TextField("IP LAN (vd: 192.168.199.1)", text: $lanHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Cá»•ng SSH LAN", text: $lanPort)
                        .keyboardType(.numberPad)
                }

                Section("ÄÆ°á»ng káº¿t ná»‘i Tá»« xa / VPN / Tailscale") {
                    TextField("Host / IP VPN (vd: rtmp.vn hoáº·c 100.64.x.x)", text: $vpnHost)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Cá»•ng SSH VPN", text: $vpnPort)
                        .keyboardType(.numberPad)
                }

                Section("XÃ¡c thá»±c SSH & LuCI Web") {
                    TextField("TÃ i khoáº£n SSH", text: $sshUsername)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    if !availableKeyIDs.isEmpty {
                        Picker("KhÃ³a SSH Ä‘Ã£ táº¡o", selection: $sshKeyID) {
                            ForEach(availableKeyIDs, id: \.self) { id in
                                Text(id).tag(id)
                            }
                        }
                    }
                    TextField("MÃ£ khÃ³a Keychain (Key ID)", text: $sshKeyID)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()

                    TextField("Äá»‹a chá»‰ LuCI Web (tÃ¹y chá»n)", text: $luciURLString)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            }
            .navigationTitle(existingProfile == nil ? "ThÃªm Router" : "Sá»­a Router")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Há»§y") { dismiss() }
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
