import Foundation

/// 아이폰이 맥을 제어하는 경로
enum ConnectionMode: String, CaseIterable, Identifiable {
    /// 맥에 설치한 MacRemote Helper 앱과 통신 (실시간 동기화, 소프트웨어 디밍 내장)
    case helper
    /// 맥의 원격 로그인(SSH)으로 m1ddc·osascript·pmset 명령 실행 (헬퍼 앱 불필요)
    case ssh

    var id: String { rawValue }

    var title: String {
        switch self {
        case .helper: return "헬퍼 앱"
        case .ssh: return "SSH"
        }
    }
}

struct HelperSettings: Equatable {
    var macName: String
    var code: String

    var isComplete: Bool { !macName.isEmpty && code.count == RemoteConstants.codeLength }
}

struct SSHSettings: Equatable {
    var host: String
    var port: Int
    var username: String
    var password: String

    var isComplete: Bool { !host.isEmpty && !username.isEmpty && !password.isEmpty }
}

/// 설정 저장: 일반 값은 UserDefaults, 비밀값은 Keychain
enum SettingsStore {
    private static let defaults = UserDefaults.standard

    static var mode: ConnectionMode {
        get { ConnectionMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .helper }
        set { defaults.set(newValue.rawValue, forKey: "mode") }
    }

    static var helper: HelperSettings {
        get {
            HelperSettings(
                macName: defaults.string(forKey: "helper.macName") ?? "",
                code: Keychain.get("helper.code") ?? ""
            )
        }
        set {
            defaults.set(newValue.macName, forKey: "helper.macName")
            Keychain.set(newValue.code, for: "helper.code")
        }
    }

    static var ssh: SSHSettings {
        get {
            SSHSettings(
                host: defaults.string(forKey: "ssh.host") ?? "",
                port: defaults.object(forKey: "ssh.port") as? Int ?? 22,
                username: defaults.string(forKey: "ssh.username") ?? "",
                password: Keychain.get("ssh.password") ?? ""
            )
        }
        set {
            defaults.set(newValue.host, forKey: "ssh.host")
            defaults.set(newValue.port, forKey: "ssh.port")
            defaults.set(newValue.username, forKey: "ssh.username")
            Keychain.set(newValue.password, for: "ssh.password")
        }
    }

    /// SSH 호스트 키 (처음 연결할 때 저장하고 이후 바뀌면 연결 거부)
    static func trustedHostKey(for host: String) -> String? {
        defaults.string(forKey: "ssh.hostKey.\(host)")
    }

    static func setTrustedHostKey(_ key: String?, for host: String) {
        defaults.set(key, forKey: "ssh.hostKey.\(host)")
    }
}
