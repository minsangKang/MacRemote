import Foundation

/// 화면이 바라보는 상태. 설정된 연결 방식에 맞는 백엔드를 만들어 쓴다.
@MainActor
final class RemoteSession: ObservableObject {
    @Published private(set) var mode: ConnectionMode = SettingsStore.mode
    @Published private(set) var state: RemoteState?
    @Published private(set) var status: ConnectionStatus = .notConfigured

    private var backend: RemoteBackend?

    init() {
        reload()
    }

    var isConfigured: Bool {
        switch mode {
        case .helper: return SettingsStore.helper.isComplete
        case .ssh: return SettingsStore.ssh.isComplete
        }
    }

    /// 설정이 바뀌면 호출: 기존 연결을 끊고 새 방식으로 다시 연결한다.
    func reload() {
        backend?.stop()
        backend = nil
        state = nil
        mode = SettingsStore.mode

        guard isConfigured else {
            status = .notConfigured
            return
        }

        let backend: RemoteBackend
        switch mode {
        case .helper: backend = HelperBackend(settings: SettingsStore.helper)
        case .ssh: backend = SSHBackend(settings: SettingsStore.ssh)
        }
        backend.onState = { [weak self] state in
            Task { @MainActor in self?.state = state }
        }
        backend.onStatus = { [weak self] status in
            Task { @MainActor in self?.status = status }
        }
        self.backend = backend
        status = .connecting
        backend.start()
    }

    func refresh() {
        backend?.refresh()
    }

    func suspend() {
        backend?.stop()
    }

    func send(_ command: RemoteCommand) {
        applyOptimistically(command)
        backend?.send(command)
    }

    /// 슬라이더가 서버 응답을 기다리지 않고 바로 반응하도록 로컬 상태를 먼저 바꾼다.
    private func applyOptimistically(_ command: RemoteCommand) {
        guard var state else { return }
        switch command {
        case let .setBrightness(id, value):
            if let index = state.displays.firstIndex(where: { $0.id == id }) {
                state.displays[index].brightness = value
            }
        case let .setVolume(value):
            state.volume = value
        case let .setMute(value):
            state.muted = value
        case let .scheduleSleep(date):
            state.scheduledSleep = date
        case .cancelSleep:
            state.scheduledSleep = nil
        case .getState, .sleepNow:
            return
        }
        self.state = state
    }
}
