import Foundation
import ServiceManagement

/// 기능 모듈과 서버를 연결하는 헬퍼의 중심 객체
final class HelperModel: ObservableObject {
    static let shared = HelperModel()

    let displays = DisplayManager()
    let volume = VolumeController()
    let sleep = SleepController()
    let server = RemoteServer()

    @Published private(set) var pairingCode: String
    @Published var launchAtLogin: Bool = SMAppService.mainApp.status == .enabled {
        didSet { updateLaunchAtLogin() }
    }

    private static let codeKey = "pairingCode"
    private var broadcastScheduled = false

    let macName: String = Host.current().localizedName ?? "Mac"

    private init() {
        pairingCode = UserDefaults.standard.string(forKey: Self.codeKey) ?? Self.generateCode()
        UserDefaults.standard.set(pairingCode, forKey: Self.codeKey)

        displays.onChange = { [weak self] in self?.scheduleBroadcast() }
        volume.onChange = { [weak self] in self?.scheduleBroadcast() }
        sleep.onChange = { [weak self] in self?.scheduleBroadcast() }

        server.stateProvider = { [weak self] in self?.state ?? RemoteState(macName: "", displays: []) }
        server.onCommand = { [weak self] in self?.handle($0) }
        server.start(code: pairingCode, serviceName: macName)
    }

    var state: RemoteState {
        RemoteState(
            macName: macName,
            displays: displays.displays,
            volume: volume.volume,
            muted: volume.muted,
            outputDeviceName: volume.deviceName,
            scheduledSleep: sleep.scheduledDate
        )
    }

    func regenerateCode() {
        pairingCode = Self.generateCode()
        UserDefaults.standard.set(pairingCode, forKey: Self.codeKey)
        server.start(code: pairingCode, serviceName: macName)
    }

    private func handle(_ command: RemoteCommand) {
        switch command {
        case .getState:
            break
        case let .setBrightness(displayID, value):
            displays.setBrightness(displayID: displayID, value: value)
        case let .setVolume(value):
            volume.setVolume(value)
        case let .setMute(value):
            volume.setMuted(value)
        case .sleepNow:
            sleep.sleepNow()
        case let .scheduleSleep(date):
            sleep.schedule(at: date)
        case .cancelSleep:
            sleep.cancel()
        }
    }

    /// 슬라이더 조작 중 상태가 연달아 바뀌어도 50ms에 한 번만 전송한다.
    private func scheduleBroadcast() {
        objectWillChange.send()
        guard !broadcastScheduled else { return }
        broadcastScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.broadcastScheduled = false
            self.server.broadcast(self.state)
        }
    }

    private func updateLaunchAtLogin() {
        do {
            if launchAtLogin {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            NSLog("로그인 시 실행 설정 실패: \(error.localizedDescription)")
        }
    }

    private static func generateCode() -> String {
        (0..<RemoteConstants.codeLength).map { _ in String(Int.random(in: 0...9)) }.joined()
    }
}
