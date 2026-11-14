import Foundation

enum ConnectionStatus: Equatable {
    case notConfigured
    case connecting
    case connected
    /// 연결이 끊겼거나 실패함 (맥이 잠들었을 때 포함)
    case failed(String)

    var isConnected: Bool { self == .connected }
}

/// 맥과 통신하는 경로. 헬퍼 앱 방식과 SSH 방식이 같은 명령·상태 형식을 쓴다.
protocol RemoteBackend: AnyObject {
    var onState: ((RemoteState) -> Void)? { get set }
    var onStatus: ((ConnectionStatus) -> Void)? { get set }

    func start()
    func stop()
    /// 앱이 다시 활성화됐을 때 상태를 새로 가져오거나 재연결한다
    func refresh()
    func send(_ command: RemoteCommand)
}
