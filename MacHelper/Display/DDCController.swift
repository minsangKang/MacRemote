import CoreGraphics
import Foundation
import IOKit

// Apple Silicon 외부 모니터 DDC/CI 제어.
// 패킷 구성과 타이밍은 MonitorControl(Arm64DDC.swift, MIT)과 m1ddc(MIT)를 참고했다.

private enum IOAV {
    typealias CreateWithServiceFn = @convention(c) (UnsafeRawPointer?, io_service_t) -> UnsafeMutableRawPointer?
    typealias I2CFn = @convention(c) (UnsafeMutableRawPointer, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    typealias CoreDisplayInfoFn = @convention(c) (CGDirectDisplayID) -> Unmanaged<CFDictionary>?

    static let iokit = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    static let coreDisplay = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_NOW)

    static let createWithService: CreateWithServiceFn? = symbol(iokit, "IOAVServiceCreateWithService")
    static let readI2C: I2CFn? = symbol(iokit, "IOAVServiceReadI2C")
    static let writeI2C: I2CFn? = symbol(iokit, "IOAVServiceWriteI2C")
    static let displayInfo: CoreDisplayInfoFn? = symbol(coreDisplay, "CoreDisplay_DisplayCreateInfoDictionary")

    static func symbol<T>(_ handle: UnsafeMutableRawPointer?, _ name: String) -> T? {
        guard let handle, let sym = dlsym(handle, name) else { return nil }
        return unsafeBitCast(sym, to: T.self)
    }
}

/// 외부 모니터 한 대와의 DDC 채널
final class DDCDisplay {
    static let brightnessCode: UInt8 = 0x10

    private let service: UnsafeMutableRawPointer
    /// 모든 DDC 통신은 이 큐에서 순서대로 실행 (usleep으로 블로킹되므로 메인 스레드 금지)
    private let queue = DispatchQueue(label: "com.klab.MacRemote.ddc")
    private(set) var maxValue: UInt16 = 100

    private var pendingValue: Double?
    private var writeScheduled = false

    init(service: UnsafeMutableRawPointer) {
        self.service = service
    }

    deinit {
        Unmanaged<AnyObject>.fromOpaque(service).release()
    }

    /// 현재 밝기를 0~1로 읽는다. 실패하면 nil.
    func readBrightness(completion: @escaping (Double?) -> Void) {
        queue.async {
            let result = self.read(command: Self.brightnessCode)
            if let result, result.max > 0 { self.maxValue = result.max }
            let normalized = result.map { Double($0.current) / Double(max($0.max, 1)) }
            DispatchQueue.main.async { completion(normalized) }
        }
    }

    /// 슬라이더 드래그처럼 연속 호출돼도 100ms 간격으로 마지막 값만 전송한다.
    func setBrightness(_ value: Double) {
        queue.async {
            self.pendingValue = value
            guard !self.writeScheduled else { return }
            self.writeScheduled = true
            self.queue.asyncAfter(deadline: .now() + 0.1) {
                self.writeScheduled = false
                guard let value = self.pendingValue else { return }
                self.pendingValue = nil
                let raw = UInt16((min(max(value, 0), 1) * Double(self.maxValue)).rounded())
                if !self.write(command: Self.brightnessCode, value: raw) {
                    _ = self.write(command: Self.brightnessCode, value: raw)
                }
            }
        }
    }

    // MARK: - DDC 패킷

    private func read(command: UInt8) -> (current: UInt16, max: UInt16)? {
        var send: [UInt8] = [command]
        var reply = [UInt8](repeating: 0, count: 11)
        guard communicate(send: &send, reply: &reply) else { return nil }
        let maxValue = UInt16(reply[6]) << 8 | UInt16(reply[7])
        let current = UInt16(reply[8]) << 8 | UInt16(reply[9])
        return (current, maxValue)
    }

    private func write(command: UInt8, value: UInt16) -> Bool {
        var send: [UInt8] = [command, UInt8(value >> 8), UInt8(value & 0xFF)]
        var reply: [UInt8] = []
        return communicate(send: &send, reply: &reply)
    }

    private func communicate(send: inout [UInt8], reply: inout [UInt8]) -> Bool {
        guard let writeI2C = IOAV.writeI2C, let readI2C = IOAV.readI2C else { return false }

        // [0x80 | 길이, opcode(읽기 0x01 / 쓰기 0x03), 데이터..., 체크섬]
        var packet: [UInt8] = [UInt8(0x80 | (send.count + 1)), UInt8(send.count)] + send + [0]
        packet[packet.count - 1] = Self.checksum(
            initial: send.count == 1 ? 0x6E : 0x6E ^ 0x51,
            data: packet, start: 0, end: packet.count - 2
        )

        for _ in 0..<4 {
            var success = false
            for _ in 0..<2 {
                usleep(10_000)
                success = writeI2C(service, 0x37, 0x51, &packet, UInt32(packet.count)) == kIOReturnSuccess
            }
            if !reply.isEmpty {
                usleep(50_000)
                if readI2C(service, 0x37, 0x51, &reply, UInt32(reply.count)) == kIOReturnSuccess {
                    success = Self.checksum(initial: 0x50, data: reply, start: 0, end: reply.count - 2) == reply[reply.count - 1]
                } else {
                    success = false
                }
            }
            if success { return true }
            usleep(20_000)
        }
        return false
    }

    private static func checksum(initial: UInt8, data: [UInt8], start: Int, end: Int) -> UInt8 {
        var value = initial
        for i in start...end { value ^= data[i] }
        return value
    }
}

enum DDCController {
    private struct ServiceEntry {
        let framebufferPath: String
        let vendor: Int?
        let product: Int?
        let serial: Int?
        let service: UnsafeMutableRawPointer
    }

    /// 연결된 외부 디스플레이마다 DDC 채널을 찾아 CGDirectDisplayID와 짝지어 반환한다.
    static func discover(displayIDs: [CGDirectDisplayID]) -> [CGDirectDisplayID: DDCDisplay] {
        var entries = serviceEntries()
        var result: [CGDirectDisplayID: DDCDisplay] = [:]
        let externals = displayIDs.filter { CGDisplayIsBuiltin($0) == 0 }

        // 1순위: CoreDisplay가 알려주는 IODisplayLocation과 프레임버퍼 경로 일치
        for id in externals {
            guard let location = ioLocation(of: id),
                  let index = entries.firstIndex(where: { $0.framebufferPath == location }) else { continue }
            result[id] = DDCDisplay(service: entries.remove(at: index).service)
        }

        // 2순위: EDID 제조사·모델·시리얼 일치
        for id in externals where result[id] == nil {
            let vendor = Int(CGDisplayVendorNumber(id))
            let product = Int(CGDisplayModelNumber(id))
            let serial = Int(CGDisplaySerialNumber(id))
            guard let index = entries.firstIndex(where: {
                $0.vendor == vendor && $0.product == product && ($0.serial == nil || $0.serial == serial || serial == 0)
            }) else { continue }
            result[id] = DDCDisplay(service: entries.remove(at: index).service)
        }

        for entry in entries {
            Unmanaged<AnyObject>.fromOpaque(entry.service).release()
        }
        return result
    }

    private static func ioLocation(of id: CGDirectDisplayID) -> String? {
        guard let info = IOAV.displayInfo?(id)?.takeRetainedValue() as? [String: Any] else { return nil }
        return info["IODisplayLocation"] as? String
    }

    /// IORegistry를 순서대로 훑으며, 프레임버퍼(AppleCLCD2) 바로 뒤에 나오는 외부 DCPAVServiceProxy를 그 프레임버퍼의 DDC 채널로 본다.
    private static func serviceEntries() -> [ServiceEntry] {
        guard let createWithService = IOAV.createWithService else { return [] }

        var iterator = io_iterator_t()
        guard IORegistryCreateIterator(kIOMainPortDefault, kIOServicePlane, IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var entries: [ServiceEntry] = []
        var framebuffer: (path: String, vendor: Int?, product: Int?, serial: Int?)?

        while true {
            let entry = IOIteratorNext(iterator)
            guard entry != 0 else { break }
            defer { IOObjectRelease(entry) }

            var nameBuffer = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(entry, &nameBuffer)
            let name = String(cString: nameBuffer)

            if name == "AppleCLCD2" || name == "IOMobileFramebufferShim" {
                var pathBuffer = [CChar](repeating: 0, count: 512)
                IORegistryEntryGetPath(entry, kIOServicePlane, &pathBuffer)
                let attributes = property(entry, "DisplayAttributes") as? [String: Any]
                let product = attributes?["ProductAttributes"] as? [String: Any]
                framebuffer = (
                    String(cString: pathBuffer),
                    product?["LegacyManufacturerID"] as? Int,
                    product?["ProductID"] as? Int,
                    product?["SerialNumber"] as? Int
                )
            } else if name == "DCPAVServiceProxy", let fb = framebuffer {
                guard property(entry, "Location") as? String == "External",
                      let service = createWithService(nil, entry) else { continue }
                entries.append(ServiceEntry(framebufferPath: fb.path, vendor: fb.vendor, product: fb.product, serial: fb.serial, service: service))
                framebuffer = nil
            }
        }
        return entries
    }

    private static func property(_ entry: io_registry_entry_t, _ key: String) -> Any? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
    }
}
