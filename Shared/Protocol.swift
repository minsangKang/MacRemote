import Foundation

enum RemoteConstants {
    static let serviceType = "_macremote._tcp"
    static let pskIdentity = "macremote"
    static let codeLength = 6
}

/// 모니터 밝기를 조절하는 방식
enum BrightnessMethod: String, Codable {
    /// Apple 디스플레이·내장 디스플레이 (DisplayServices)
    case native
    /// 외부 모니터 백라이트 (DDC/CI)
    case ddc
    /// 감마 테이블로 화면만 어둡게 (DDC가 안 되는 모니터)
    case software
    /// 조절할 수 없음 (SSH 방식에서 DDC 실패 + BetterDisplay 없음)
    case unavailable
}

struct DisplayInfo: Codable, Identifiable, Equatable {
    /// 디스플레이 UUID (재부팅 후에도 유지)
    var id: String
    var name: String
    var method: BrightnessMethod
    /// 0~1
    var brightness: Double
}

struct RemoteState: Codable, Equatable {
    var macName: String
    var displays: [DisplayInfo]
    /// 0~1, 조절할 수 없는 출력 장치면 nil
    var volume: Double?
    var muted: Bool?
    var outputDeviceName: String?
    var scheduledSleep: Date?
}

/// 아이폰 → 맥
enum RemoteCommand: Codable {
    case getState
    case setBrightness(displayID: String, value: Double)
    case setVolume(Double)
    case setMute(Bool)
    case sleepNow
    case scheduleSleep(at: Date)
    case cancelSleep
}

/// 맥 → 아이폰
enum ServerMessage: Codable {
    case state(RemoteState)
    case error(String)
}

enum MessageCoding {
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .secondsSince1970
        return e
    }()

    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .secondsSince1970
        return d
    }()
}
