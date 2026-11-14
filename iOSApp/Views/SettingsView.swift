import SwiftUI

/// 연결 방식 선택과 방식별 연결 정보
struct SettingsView: View {
    @EnvironmentObject private var session: RemoteSession
    @Environment(\.dismiss) private var dismiss
    @StateObject private var discovery = HelperDiscovery()

    @State private var mode = SettingsStore.mode
    @State private var helper = SettingsStore.helper
    @State private var ssh = SettingsStore.ssh
    @State private var portText = String(SettingsStore.ssh.port)
    @State private var hostKeyCleared = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("연결 방식", selection: $mode) {
                        ForEach(ConnectionMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                } footer: {
                    Text(modeDescription)
                }

                switch mode {
                case .helper: helperSections
                case .ssh: sshSections
                }
            }
            .navigationTitle("설정")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("닫기") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("저장") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear { discovery.start() }
            .onDisappear { discovery.stop() }
        }
    }

    private var modeDescription: String {
        switch mode {
        case .helper:
            return "맥에 MacRemote Helper 앱을 실행해 두고 연결해요. 상태가 실시간으로 동기화되고, DDC가 안 되는 모니터는 헬퍼가 직접 어둡게 해요."
        case .ssh:
            return "맥의 원격 로그인(SSH)으로 명령을 보내요. 헬퍼 앱이 필요 없고, 상태는 5초마다 새로 읽어와요."
        }
    }

    private var canSave: Bool {
        switch mode {
        case .helper: return helper.isComplete
        case .ssh: return ssh.isComplete && Int(portText) != nil
        }
    }

    // MARK: - 헬퍼 앱

    @ViewBuilder
    private var helperSections: some View {
        Section {
            if discovery.macNames.isEmpty {
                HStack {
                    ProgressView()
                    Text("같은 Wi-Fi에서 헬퍼 앱을 찾는 중…").foregroundStyle(.secondary)
                }
            }
            ForEach(discovery.macNames, id: \.self) { name in
                Button {
                    helper.macName = name
                } label: {
                    HStack {
                        Label(name, systemImage: "macmini")
                        Spacer()
                        if helper.macName == name {
                            Image(systemName: "checkmark").foregroundStyle(.tint)
                        }
                    }
                }
                .foregroundStyle(.primary)
            }
        } header: {
            Text("맥 선택")
        } footer: {
            Text("목록에 없으면 맥에서 MacRemote Helper가 실행 중인지 확인해 주세요.")
        }

        Section {
            TextField("6자리 코드", text: $helper.code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .font(.system(.title3, design: .monospaced))
                .onChange(of: helper.code) { _, value in
                    helper.code = String(value.filter(\.isNumber).prefix(RemoteConstants.codeLength))
                }
        } header: {
            Text("페어링 코드")
        } footer: {
            Text("맥 메뉴바의 MacRemote 아이콘을 누르면 코드가 보여요.")
        }
    }

    // MARK: - SSH

    @ViewBuilder
    private var sshSections: some View {
        Section("맥 접속 정보") {
            TextField("호스트 (예: macmini.local)", text: $ssh.host)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            TextField("포트", text: $portText)
                .keyboardType(.numberPad)
            TextField("사용자 이름", text: $ssh.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            SecureField("비밀번호", text: $ssh.password)
        }

        Section {
            VStack(alignment: .leading, spacing: 6) {
                Text("1. 시스템 설정 → 일반 → 공유 → 원격 로그인 켜기")
                Text("2. 터미널에서 brew install m1ddc")
                Text("3. (선택) DDC가 안 되는 모니터: BetterDisplay 실행 + brew install waydabber/betterdisplay/betterdisplaycli")
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
        } header: {
            Text("맥 준비")
        }

        Section {
            Button("저장된 호스트 키 지우기", role: .destructive) {
                SettingsStore.setTrustedHostKey(nil, for: ssh.host)
                hostKeyCleared = true
            }
            .disabled(ssh.host.isEmpty || SettingsStore.trustedHostKey(for: ssh.host) == nil && !hostKeyCleared)
        } footer: {
            Text(hostKeyCleared
                 ? "다음 연결 때 맥의 호스트 키를 새로 저장해요."
                 : "처음 연결할 때 맥의 호스트 키를 저장하고, 이후 키가 바뀌면 연결을 막아요. 맥을 재설치했다면 지워 주세요.")
        }
    }

    private func save() {
        SettingsStore.mode = mode
        switch mode {
        case .helper:
            SettingsStore.helper = helper
        case .ssh:
            ssh.port = Int(portText) ?? 22
            ssh.host = ssh.host.trimmingCharacters(in: .whitespaces)
            SettingsStore.ssh = ssh
        }
        session.reload()
        dismiss()
    }
}
