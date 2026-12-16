import Foundation
import SwiftUI

struct ProfileHeader: View {
    @AppStorage("screenlight.profile.nickname") private var nickname = ""
    @State private var showsSettings = false

    fileprivate static let defaultNickname = "我的暮光"

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.crop.circle.fill")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 4) {
                Text(nickname.isEmpty ? Self.defaultNickname : nickname)
                    .font(.title2.weight(.semibold))
                    .lineLimit(2)
                Text("记录保存在本机")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            Button {
                showsSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.tint)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("设置")
            .accessibilityIdentifier("profile-open-settings")
        }
        .padding(.vertical, 10)
        .sheet(isPresented: $showsSettings) {
            ProfileSettingsView(nickname: $nickname)
        }
    }
}

private struct ProfileSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var nickname: String

    var body: some View {
        NavigationStack {
            Form {
                Section("个人资料") {
                    NavigationLink {
                        NicknameEditor(nickname: $nickname)
                    } label: {
                        LabeledContent("昵称", value: nickname.isEmpty ? ProfileHeader.defaultNickname : nickname)
                    }
                }

                Section("应用信息") {
                    NavigationLink {
                        Form {
                            Section("本机数据") {
                                Text("昵称、收藏、观看记录、搜索历史和偏好保存在这台设备。收藏、观看记录和搜索历史按片库分别保存。")
                            }
                            Section("网络连接") {
                                Text("读取自定义片库、加载在线封面或播放在线影片时，应用会连接对应的服务器。")
                            }
                        }
                        .navigationTitle("数据使用说明")
                        .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("数据使用说明", systemImage: "lock.shield")
                    }

                    NavigationLink {
                        FilmAttributionView()
                    } label: {
                        Label("开源影片署名", systemImage: "film")
                    }

                    NavigationLink {
                        Form {
                            Section("暮光TV") {
                                Text("暮光TV 是使用 SwiftUI 和 AVKit 开发的 iPhone 播放器，支持 iOS 16 及以上版本。")
                                if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
                                   !version.isEmpty {
                                    LabeledContent("版本", value: version)
                                }
                            }
                        }
                        .navigationTitle("关于")
                        .navigationBarTitleDisplayMode(.inline)
                    } label: {
                        Label("关于", systemImage: "info.circle")
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

private struct NicknameEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Binding private var nickname: String
    @State private var draft: String

    init(nickname: Binding<String>) {
        _nickname = nickname
        _draft = State(initialValue: nickname.wrappedValue)
    }

    var body: some View {
        Form {
            Section {
                TextField("昵称", text: $draft, prompt: Text(ProfileHeader.defaultNickname))
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(save)
                    .accessibilityIdentifier("profile-nickname-field")
            } footer: {
                Text("留空使用默认昵称「我的暮光」。")
            }
        }
        .navigationTitle("编辑昵称")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存", action: save)
                    .accessibilityIdentifier("profile-save-nickname")
            }
        }
    }

    private func save() {
        nickname = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        dismiss()
    }
}

private struct FilmAttributionView: View {
    var body: some View {
        Form {
            Section("影片许可") {
                Text("内置预览及封面来自 Blender Foundation 出品的开源短片。预览经过剪辑与转码，封面取自原有画面。项目标志及商标权利由各自权利人保留。")
                Link("查看 CC BY 3.0 许可", destination: URL(string: "https://creativecommons.org/licenses/by/3.0/")!)
            }
            Section("大雄兔（Big Buck Bunny，2008）") {
                Text("© 2008 Blender Foundation | peach.blender.org\n导演 Sacha Goedegebure")
                Link("Peach 项目许可声明",
                     destination: URL(string: "https://media.xiph.org/BBB/BBB-1080-png/README.txt")!)
            }
            Section("辛特尔（Sintel，2010）") {
                Text("© Blender Foundation | durian.blender.org\n导演 Colin Levy")
                Link("Durian 项目许可声明",
                     destination: URL(string: "https://media.xiph.org/sintel/README.txt")!)
            }
            Section("钢铁之泪（Tears of Steel，2012）") {
                Text("(CC) Blender Foundation | mango.blender.org\n导演 Ian Hubert。演员保留肖像与隐私权。")
                Link("Mango 项目许可声明",
                     destination: URL(string: "https://media.xiph.org/tearsofsteel/tearsofsteel-1080-png/README.txt")!)
            }
        }
        .navigationTitle("开源影片署名")
        .navigationBarTitleDisplayMode(.inline)
    }
}
