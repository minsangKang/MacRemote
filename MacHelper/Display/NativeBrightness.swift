import CoreGraphics
import Foundation

/// Apple 디스플레이·내장 디스플레이 밝기 (비공개 DisplayServices 프레임워크)
enum NativeBrightness {
    private typealias GetFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChangeFn = @convention(c) (CGDirectDisplayID) -> Bool

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)

    private static let getFn: GetFn? = symbol("DisplayServicesGetBrightness")
    private static let setFn: SetFn? = symbol("DisplayServicesSetBrightness")
    private static let canChangeFn: CanChangeFn? = symbol("DisplayServicesCanChangeBrightness")

    private static func symbol<T>(_ name: String) -> T? {
        guard let handle, let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: T.self)
    }

    /// 내장 디스플레이이거나 Apple 제조 디스플레이일 때만 사용 (일반 외부 모니터는 DDC로 처리)
    static func isSupported(_ id: CGDirectDisplayID) -> Bool {
        let isAppleDisplay = CGDisplayIsBuiltin(id) != 0 || CGDisplayVendorNumber(id) == 0x610
        guard isAppleDisplay, getFn != nil, setFn != nil else { return false }
        return canChangeFn?(id) ?? true
    }

    static func get(_ id: CGDirectDisplayID) -> Double? {
        var value: Float = 0
        guard let getFn, getFn(id, &value) == 0 else { return nil }
        return Double(value)
    }

    @discardableResult
    static func set(_ id: CGDirectDisplayID, _ value: Double) -> Bool {
        guard let setFn else { return false }
        return setFn(id, Float(min(max(value, 0), 1))) == 0
    }
}
