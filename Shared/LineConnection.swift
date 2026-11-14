import CryptoKit
import Foundation
import Network

enum RemoteTLS {
    /// 페어링 코드로 TLS-PSK를 구성한다. 코드가 다르면 핸드셰이크 단계에서 연결이 거부된다.
    static func parameters(code: String) -> NWParameters {
        let tlsOptions = NWProtocolTLS.Options()

        let digest = SHA256.hash(data: Data("macremote-psk:\(code)".utf8))
        let keyData = Data(digest).withUnsafeBytes { DispatchData(bytes: $0) }
        let identityData = Data(RemoteConstants.pskIdentity.utf8).withUnsafeBytes { DispatchData(bytes: $0) }

        sec_protocol_options_add_pre_shared_key(
            tlsOptions.securityProtocolOptions,
            keyData as __DispatchData,
            identityData as __DispatchData
        )
        sec_protocol_options_append_tls_ciphersuite(
            tlsOptions.securityProtocolOptions,
            tls_ciphersuite_t(rawValue: UInt16(TLS_PSK_WITH_AES_128_GCM_SHA256))!
        )

        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.enableKeepalive = true
        tcpOptions.keepaliveIdle = 10

        let params = NWParameters(tls: tlsOptions, tcp: tcpOptions)
        params.includePeerToPeer = true
        return params
    }
}

/// NWConnection 위에서 줄바꿈으로 구분된 JSON 메시지를 주고받는다.
final class LineConnection<Incoming: Decodable, Outgoing: Encodable> {
    let connection: NWConnection
    var onMessage: ((Incoming) -> Void)?
    var onStateChange: ((NWConnection.State) -> Void)?

    private var buffer = Data()

    init(connection: NWConnection) {
        self.connection = connection
    }

    func start() {
        connection.stateUpdateHandler = { [weak self] state in
            self?.onStateChange?(state)
        }
        connection.start(queue: .main)
        receive()
    }

    func cancel() {
        connection.stateUpdateHandler = nil
        connection.cancel()
    }

    func send(_ message: Outgoing) {
        guard var data = try? MessageCoding.encoder.encode(message) else { return }
        data.append(0x0A)
        connection.send(content: data, completion: .contentProcessed { _ in })
    }

    private func receive() {
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, isComplete, error in
            guard let self else { return }
            if let data, !data.isEmpty {
                self.buffer.append(data)
                self.drainLines()
            }
            if isComplete || error != nil {
                self.connection.cancel()
                return
            }
            self.receive()
        }
    }

    private func drainLines() {
        while let newline = buffer.firstIndex(of: 0x0A) {
            let line = buffer[buffer.startIndex..<newline]
            buffer.removeSubrange(buffer.startIndex...newline)
            if let message = try? MessageCoding.decoder.decode(Incoming.self, from: line) {
                onMessage?(message)
            }
        }
    }
}
