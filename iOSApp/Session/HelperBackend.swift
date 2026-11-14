import Foundation
import Network

/// 맥의 MacRemote Helper 앱과 Bonjour + TLS-PSK로 통신한다.
final class HelperBackend: RemoteBackend {
    typealias Client = LineConnection<ServerMessage, RemoteCommand>

    var onState: ((RemoteState) -> Void)?
    var onStatus: ((ConnectionStatus) -> Void)?

    private let settings: HelperSettings
    private var browser: NWBrowser?
    private var client: Client?
    private var isRunning = false
    private var retryDelay: TimeInterval = 1
    private var everConnected = false

    init(settings: HelperSettings) {
        self.settings = settings
    }

    func start() {
        guard !isRunning else { return }
        isRunning = true
        browse()
    }

    func stop() {
        isRunning = false
        browser?.cancel()
        browser = nil
        client?.cancel()
        client = nil
    }

    func refresh() {
        if client == nil {
            stop()
            start()
        } else {
            client?.send(.getState)
        }
    }

    func send(_ command: RemoteCommand) {
        client?.send(command)
    }

    /// 페어링한 맥 이름으로 Bonjour 서비스를 찾는다.
    private func browse() {
        browser?.cancel()
        let browser = NWBrowser(for: .bonjour(type: RemoteConstants.serviceType, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            guard let self, self.client == nil else { return }
            if let result = results.first(where: { Self.serviceName(of: $0.endpoint) == self.settings.macName }) {
                self.connect(to: result.endpoint)
            }
        }
        browser.stateUpdateHandler = { [weak self] state in
            if case let .failed(error) = state {
                self?.onStatus?(.failed("맥을 찾을 수 없어요: \(error.localizedDescription)"))
            }
        }
        browser.start(queue: .main)
        self.browser = browser
        onStatus?(.connecting)

        // 일정 시간 안에 못 찾으면 상태를 알려준다 (계속 탐색은 유지)
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { [weak self] in
            guard let self, self.isRunning, self.client == nil else { return }
            self.onStatus?(.failed("\(self.settings.macName)을(를) 찾을 수 없어요. 맥이 잠자기 상태이거나 헬퍼 앱이 꺼져 있을 수 있어요."))
        }
    }

    private func connect(to endpoint: NWEndpoint) {
        let connection = NWConnection(to: endpoint, using: RemoteTLS.parameters(code: settings.code))
        let client = Client(connection: connection)
        client.onMessage = { [weak self] message in
            switch message {
            case let .state(state): self?.onState?(state)
            case let .error(text): self?.onStatus?(.failed(text))
            }
        }
        client.onStateChange = { [weak self, weak client] state in
            guard let self, let client, self.client === client else { return }
            switch state {
            case .ready:
                self.everConnected = true
                self.retryDelay = 1
                self.onStatus?(.connected)
                client.send(.getState)
            case let .waiting(error), let .failed(error):
                let message = self.everConnected
                    ? "맥과 연결이 끊겼어요. 다시 연결하는 중이에요."
                    : "연결할 수 없어요. 페어링 코드를 확인해 주세요. (\(error.localizedDescription))"
                self.onStatus?(.failed(message))
                self.scheduleReconnect()
            case .cancelled:
                break
            default:
                break
            }
        }
        self.client = client
        onStatus?(.connecting)
        client.start()

        // 페어링 코드가 틀리면 TLS 핸드셰이크가 끝나지 않고 멈춰 있으므로 시간 제한을 둔다
        DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [weak self, weak client] in
            guard let self, let client, self.client === client, client.connection.state != .ready else { return }
            self.onStatus?(.failed(self.everConnected
                ? "맥이 응답하지 않아요. 다시 연결하는 중이에요."
                : "연결할 수 없어요. 페어링 코드를 확인해 주세요."))
            self.scheduleReconnect()
        }
    }

    /// 지수 백오프로 재연결 (최대 30초 간격)
    private func scheduleReconnect() {
        client?.cancel()
        client = nil
        guard isRunning else { return }
        let delay = retryDelay
        retryDelay = min(retryDelay * 2, 30)
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self, self.isRunning, self.client == nil else { return }
            self.browse()
        }
    }

    static func serviceName(of endpoint: NWEndpoint) -> String? {
        if case let .service(name, _, _, _) = endpoint { return name }
        return nil
    }
}

/// 페어링 화면에서 주변 맥 목록을 보여주기 위한 탐색기
@MainActor
final class HelperDiscovery: ObservableObject {
    @Published private(set) var macNames: [String] = []
    private var browser: NWBrowser?

    func start() {
        let browser = NWBrowser(for: .bonjour(type: RemoteConstants.serviceType, domain: nil), using: .tcp)
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            let names = results.compactMap { HelperBackend.serviceName(of: $0.endpoint) }
            Task { @MainActor in self?.macNames = Array(Set(names)).sorted() }
        }
        browser.start(queue: .main)
        self.browser = browser
    }

    func stop() {
        browser?.cancel()
        browser = nil
    }
}
