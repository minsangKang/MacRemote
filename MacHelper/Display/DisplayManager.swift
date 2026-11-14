import AppKit
import CoreGraphics
import Foundation

/// 연결된 디스플레이 목록과 모니터별 밝기 조절 방식을 관리한다.
/// 방식 결정 순서: Apple/내장 디스플레이 → native, DDC 읽기 성공 → ddc, 실패 → software
final class DisplayManager: ObservableObject {
    @Published private(set) var displays: [DisplayInfo] = []
    var onChange: (() -> Void)?

    private var displayIDs: [String: CGDirectDisplayID] = [:]
    private var ddcDisplays: [CGDirectDisplayID: DDCDisplay] = [:]
    private let dimmer = GammaDimmer()
    private var refreshGeneration = 0
    private var pendingRefresh: DispatchWorkItem?

    init() {
        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in
            self?.scheduleRefresh()
        }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // 깨어난 직후에는 디스플레이가 아직 준비되지 않았을 수 있어 잠시 기다린다
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { self?.refresh() }
        }
        refresh()
    }

    func restoreGamma() {
        dimmer.restoreAll()
    }

    func setBrightness(displayID: String, value: Double) {
        guard let index = displays.firstIndex(where: { $0.id == displayID }),
              let cgID = displayIDs[displayID] else { return }
        let value = min(max(value, 0), 1)

        switch displays[index].method {
        case .native:
            NativeBrightness.set(cgID, value)
        case .ddc:
            ddcDisplays[cgID]?.setBrightness(value)
        case .software:
            dimmer.set(cgID, value: value)
            UserDefaults.standard.set(value, forKey: softwareKey(displayID))
        case .unavailable:
            return
        }
        displays[index].brightness = value
        onChange?()
    }

    // MARK: - 목록 갱신

    /// 디스플레이 변경 알림이 연달아 와도 마지막 한 번만 갱신한다.
    private func scheduleRefresh() {
        pendingRefresh?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.refresh() }
        pendingRefresh = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    func refresh() {
        refreshGeneration += 1
        let generation = refreshGeneration

        let ids = activeDisplayIDs()
        let names = displayNames(for: ids)
        ddcDisplays = DDCController.discover(displayIDs: ids)
        dimmer.reapplyAll()

        var infos: [DisplayInfo] = []
        var idMap: [String: CGDirectDisplayID] = [:]

        for id in ids {
            guard let uuid = Self.uuid(of: id) else { continue }
            idMap[uuid] = id
            let name = names[id] ?? "디스플레이 \(id)"

            if NativeBrightness.isSupported(id) {
                infos.append(DisplayInfo(id: uuid, name: name, method: .native, brightness: NativeBrightness.get(id) ?? 1))
            } else if let ddc = ddcDisplays[id] {
                // DDC 읽기 결과가 오기 전까지는 ddc로 표시, 실패하면 software로 전환
                let previous = displays.first { $0.id == uuid }?.brightness ?? 1
                infos.append(DisplayInfo(id: uuid, name: name, method: .ddc, brightness: previous))
                ddc.readBrightness { [weak self] value in
                    self?.applyProbeResult(uuid: uuid, value: value, generation: generation)
                }
            } else {
                infos.append(softwareInfo(uuid: uuid, name: name, cgID: id))
            }
        }

        displayIDs = idMap
        displays = infos
        onChange?()
    }

    private func applyProbeResult(uuid: String, value: Double?, generation: Int) {
        guard generation == refreshGeneration,
              let index = displays.firstIndex(where: { $0.id == uuid }),
              let cgID = displayIDs[uuid] else { return }
        if let value {
            displays[index].brightness = value
        } else {
            ddcDisplays[cgID] = nil
            displays[index] = softwareInfo(uuid: uuid, name: displays[index].name, cgID: cgID)
        }
        onChange?()
    }

    private func softwareInfo(uuid: String, name: String, cgID: CGDirectDisplayID) -> DisplayInfo {
        let saved = UserDefaults.standard.object(forKey: softwareKey(uuid)) as? Double ?? 1
        if saved < 1 { dimmer.set(cgID, value: saved) }
        return DisplayInfo(id: uuid, name: name, method: .software, brightness: saved)
    }

    private func softwareKey(_ uuid: String) -> String { "softwareBrightness.\(uuid)" }

    // MARK: - 디스플레이 정보

    private func activeDisplayIDs() -> [CGDirectDisplayID] {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &ids, &count)
        // 화면 배치의 왼쪽부터 정렬
        return ids.sorted { CGDisplayBounds($0).minX < CGDisplayBounds($1).minX }
    }

    /// 같은 이름의 모니터가 여러 대면 배치 위치로 구분한다.
    private func displayNames(for ids: [CGDirectDisplayID]) -> [CGDirectDisplayID: String] {
        var base: [CGDirectDisplayID: String] = [:]
        for screen in NSScreen.screens {
            if let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber {
                base[CGDirectDisplayID(number.uint32Value)] = screen.localizedName
            }
        }

        var result: [CGDirectDisplayID: String] = [:]
        let groups = Dictionary(grouping: ids) { base[$0] ?? "디스플레이" }
        for (name, members) in groups {
            if members.count == 1 {
                result[members[0]] = name
            } else if members.count == 2 {
                result[members[0]] = "\(name) (왼쪽)"
                result[members[1]] = "\(name) (오른쪽)"
            } else {
                for (index, id) in members.enumerated() { result[id] = "\(name) \(index + 1)" }
            }
        }
        return result
    }

    static func uuid(of id: CGDirectDisplayID) -> String? {
        guard let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return nil }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
