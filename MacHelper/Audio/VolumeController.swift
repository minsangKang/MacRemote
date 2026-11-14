import AudioToolbox
import CoreAudio
import Foundation

/// 기본 출력 장치(외부 스피커·USB DAC 등)의 볼륨과 음소거
final class VolumeController: ObservableObject {
    /// 0~1, 조절할 수 없는 장치면 nil
    @Published private(set) var volume: Double?
    @Published private(set) var muted: Bool?
    @Published private(set) var deviceName: String?
    var onChange: (() -> Void)?

    private var deviceID = AudioDeviceID(kAudioObjectUnknown)
    private var deviceListener: AudioObjectPropertyListenerBlock?

    private var defaultDeviceAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwarePropertyDefaultOutputDevice,
        mScope: kAudioObjectPropertyScopeGlobal,
        mElement: kAudioObjectPropertyElementMain
    )
    private var volumeAddress = AudioObjectPropertyAddress(
        mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )
    private var muteAddress = AudioObjectPropertyAddress(
        mSelector: kAudioDevicePropertyMute,
        mScope: kAudioDevicePropertyScopeOutput,
        mElement: kAudioObjectPropertyElementMain
    )

    init() {
        AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, .main) { [weak self] _, _ in
            self?.attachToDefaultDevice()
        }
        attachToDefaultDevice()
    }

    func setVolume(_ value: Double) {
        guard isSettable(&volumeAddress) else { return }
        var scalar = Float32(min(max(value, 0), 1))
        AudioObjectSetPropertyData(deviceID, &volumeAddress, 0, nil, UInt32(MemoryLayout<Float32>.size), &scalar)
        // 볼륨을 올리면 음소거도 풀어준다 (macOS 볼륨 키와 같은 동작)
        if scalar > 0, muted == true { setMuted(false) }
        reload()
    }

    func setMuted(_ value: Bool) {
        guard isSettable(&muteAddress) else { return }
        var flag: UInt32 = value ? 1 : 0
        AudioObjectSetPropertyData(deviceID, &muteAddress, 0, nil, UInt32(MemoryLayout<UInt32>.size), &flag)
        reload()
    }

    // MARK: - 장치 연결

    private func attachToDefaultDevice() {
        if let deviceListener, deviceID != kAudioObjectUnknown {
            AudioObjectRemovePropertyListenerBlock(deviceID, &volumeAddress, .main, deviceListener)
            AudioObjectRemovePropertyListenerBlock(deviceID, &muteAddress, .main, deviceListener)
        }

        var id = AudioDeviceID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &defaultDeviceAddress, 0, nil, &size, &id)
        deviceID = id

        let listener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.reload() }
        deviceListener = listener
        if AudioObjectHasProperty(id, &volumeAddress) {
            AudioObjectAddPropertyListenerBlock(id, &volumeAddress, .main, listener)
        }
        if AudioObjectHasProperty(id, &muteAddress) {
            AudioObjectAddPropertyListenerBlock(id, &muteAddress, .main, listener)
        }
        reload()
    }

    private func reload() {
        volume = readVolume()
        muted = readMuted()
        deviceName = readDeviceName()
        onChange?()
    }

    private func readVolume() -> Double? {
        guard isSettable(&volumeAddress) else { return nil }
        var scalar: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        guard AudioObjectGetPropertyData(deviceID, &volumeAddress, 0, nil, &size, &scalar) == noErr else { return nil }
        return Double(scalar)
    }

    private func readMuted() -> Bool? {
        guard AudioObjectHasProperty(deviceID, &muteAddress) else { return nil }
        var flag: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        guard AudioObjectGetPropertyData(deviceID, &muteAddress, 0, nil, &size, &flag) == noErr else { return nil }
        return flag != 0
    }

    private func readDeviceName() -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    private func isSettable(_ address: inout AudioObjectPropertyAddress) -> Bool {
        guard deviceID != kAudioObjectUnknown, AudioObjectHasProperty(deviceID, &address) else { return false }
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr && settable.boolValue
    }
}
