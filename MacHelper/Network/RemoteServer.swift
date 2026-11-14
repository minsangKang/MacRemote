import Foundation
import Network

/// Bonjour로 자신을 알리고 아이폰 연결을 받는 TLS-PSK 서버
final class RemoteServer: ObservableObject {
    typealias Client = LineConnection<RemoteCommand, ServerMessage>

    @Published private(set) var clientCount = 0
    @Published private(set) var isListening = false
    @Published private(set) var lastError: String?

    var onCommand: ((RemoteCommand) -> Void)?
    var stateProvider: (() -> RemoteState)?

    private var listener: NWListener?
    private var clients: [ObjectIdentifier: Client] = [:]
    private var readyClients: Set<ObjectIdentifier> = []

    func start(code: String, serviceName: String) {
        stop()
        do {
            let listener = try NWListener(using: RemoteTLS.parameters(code: code))
            listener.service = NWListener.Service(name: serviceName, type: RemoteConstants.serviceType)
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    self.isListening = true
                    self.lastError = nil
                case .failed(let error):
                    self.isListening = false
                    self.lastError = error.localizedDescription
                    // 네트워크 변경 등으로 실패하면 잠시 뒤 다시 시작
                    DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self.start(code: code, serviceName: serviceName) }
                case .cancelled:
                    self.isListening = false
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.accept(connection)
            }
            listener.start(queue: .main)
            self.listener = listener
        } catch {
            lastError = error.localizedDescription
        }
    }

    func stop() {
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
        clients.values.forEach { $0.cancel() }
        clients.removeAll()
        readyClients.removeAll()
        clientCount = 0
    }

    func broadcast(_ state: RemoteState) {
        for (key, client) in clients where readyClients.contains(key) {
            client.send(.state(state))
        }
    }

    private func accept(_ connection: NWConnection) {
        let client = Client(connection: connection)
        let key = ObjectIdentifier(client)
        clients[key] = client

        client.onStateChange = { [weak self, weak client] state in
            guard let self, let client else { return }
            switch state {
            case .ready:
                self.readyClients.insert(key)
                self.clientCount = self.readyClients.count
                if let state = self.stateProvider?() { client.send(.state(state)) }
            case .failed, .cancelled:
                self.clients[key] = nil
                self.readyClients.remove(key)
                self.clientCount = self.readyClients.count
            default:
                break
            }
        }
        client.onMessage = { [weak self, weak client] command in
            guard let self else { return }
            if case .getState = command, let state = self.stateProvider?() {
                client?.send(.state(state))
            } else {
                self.onCommand?(command)
            }
        }
        client.start()
    }
}
