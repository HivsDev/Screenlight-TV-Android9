import SwiftUI

@MainActor
struct CatalogSourceSettings: View {
    @EnvironmentObject private var store: CatalogStore
    private let title: String
    private let compact: Bool

    init(title: String = "片库来源", compact: Bool = false) {
        self.title = title
        self.compact = compact
    }

    var body: some View {
        NavigationLink {
            CatalogSourceEditor(address: store.configuredEndpoint?.url.absoluteString ?? "")
        } label: {
            if compact {
                Label(title, systemImage: "arrow.left.arrow.right")
            } else {
                HStack {
                    Label(title, systemImage: "server.rack")
                    Spacer()
                    if store.isLoading {
                        ProgressView().accessibilityLabel("正在加载片库")
                    } else {
                        Text(store.activeHost ?? "内置离线")
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
        }
    }
}

@MainActor
private struct CatalogSourceEditor: View {
    @EnvironmentObject private var store: CatalogStore
    @State private var address: String

    init(address: String) {
        _address = State(initialValue: address)
    }

    private var endpoint: CatalogEndpoint? { CatalogEndpoint(address) }

    var body: some View {
        Form {
            Section("当前片库") {
                Label(store.activeHost ?? "内置离线片库",
                      systemImage: store.catalog.isDemo ? "film" : "cloud")

                if let message = store.errorMessage {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(message, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                        Text("可继续使用当前片库。")
                            .foregroundStyle(.secondary)
                    }
                    .font(.footnote)
                }
            }

            Section {
                TextField("HTTPS 片库地址", text: $address, prompt: Text("https://example.com/catalog.json"))
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(store.isLoading)

                if store.isLoading {
                    ProgressView("正在加载片库…")
                } else {
                    Button(endpoint != nil && endpoint == store.configuredEndpoint && store.prefersRemote
                           ? "刷新片库" : "连接片库") {
                        store.connect(address)
                    }
                    .disabled(address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            } header: {
                Text("自定义片库")
            } footer: {
                Text("使用通过 HTTPS 提供 JSON 的片库地址。封面和播放地址也须使用 HTTPS。")
            }

            if store.prefersRemote || store.isLoading || !store.catalog.isDemo {
                Section {
                    Button("切回内置离线片库") { store.useOffline() }
                }
            }
        }
        .navigationTitle("片库来源")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
    }
}
