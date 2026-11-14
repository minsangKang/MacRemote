import CoreGraphics
import Foundation

/// 감마 테이블을 낮춰 화면을 어둡게 만드는 소프트웨어 디밍.
/// 모니터 백라이트는 그대로이고, 앱이 종료되면 시스템이 원래 색으로 되돌린다.
final class GammaDimmer {
    /// 슬라이더 0일 때도 화면이 완전히 꺼지지 않도록 하는 최소 비율
    static let minimumFactor = 0.2

    private struct Table {
        var red: [CGGammaValue]
        var green: [CGGammaValue]
        var blue: [CGGammaValue]
    }

    private var originals: [CGDirectDisplayID: Table] = [:]
    private var values: [CGDirectDisplayID: Double] = [:]

    func set(_ id: CGDirectDisplayID, value: Double) {
        values[id] = min(max(value, 0), 1)
        apply(id)
    }

    func forget(_ id: CGDirectDisplayID) {
        values[id] = nil
        originals[id] = nil
    }

    /// 깨어남·디스플레이 변경 후 시스템이 감마를 초기화했을 수 있으므로 원본을 다시 읽고 재적용한다.
    func reapplyAll() {
        CGDisplayRestoreColorSyncSettings()
        originals.removeAll()
        for id in values.keys { apply(id) }
    }

    func restoreAll() {
        CGDisplayRestoreColorSyncSettings()
    }

    private func apply(_ id: CGDirectDisplayID) {
        guard let value = values[id], let original = originalTable(id) else { return }
        let factor = CGGammaValue(Self.minimumFactor + (1 - Self.minimumFactor) * value)
        let red = original.red.map { $0 * factor }
        let green = original.green.map { $0 * factor }
        let blue = original.blue.map { $0 * factor }
        CGSetDisplayTransferByTable(id, UInt32(red.count), red, green, blue)
    }

    private func originalTable(_ id: CGDirectDisplayID) -> Table? {
        if let table = originals[id] { return table }
        let capacity = Int(CGDisplayGammaTableCapacity(id))
        guard capacity > 0 else { return nil }
        var red = [CGGammaValue](repeating: 0, count: capacity)
        var green = [CGGammaValue](repeating: 0, count: capacity)
        var blue = [CGGammaValue](repeating: 0, count: capacity)
        var count: UInt32 = 0
        guard CGGetDisplayTransferByTable(id, UInt32(capacity), &red, &green, &blue, &count) == .success, count > 0 else { return nil }
        let table = Table(
            red: Array(red.prefix(Int(count))),
            green: Array(green.prefix(Int(count))),
            blue: Array(blue.prefix(Int(count)))
        )
        originals[id] = table
        return table
    }
}
