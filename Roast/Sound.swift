import AppKit
import CoreAudio

struct Sound {
  var inputs = [UInt32: String](), outputs = [UInt32: String]()
  var input: UInt32 = 0, output: UInt32 = 0
  var muted: Bool?
  static func address(_ s: UInt32, _ scope: UInt32 = kAudioObjectPropertyScopeGlobal)
    -> AudioObjectPropertyAddress
  {
    AudioObjectPropertyAddress(
      mSelector: s, mScope: scope, mElement: kAudioObjectPropertyElementMain)
  }
  static func get(
    _ selector: UInt32, id: UInt32 = 1, scope: UInt32 = kAudioObjectPropertyScopeGlobal
  ) -> UInt32? {
    var a = address(selector, scope)
    var value: UInt32 = 0
    var size: UInt32 = 4
    return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == 0 ? value : nil
  }
  init() {
    input = Self.get(kAudioHardwarePropertyDefaultInputDevice) ?? 0
    output = Self.get(kAudioHardwarePropertyDefaultOutputDevice) ?? 0
    muted = Self.get(kAudioDevicePropertyMute, id: input, scope: kAudioDevicePropertyScopeInput).map
    { $0 != 0 }
    var a = Self.address(kAudioHardwarePropertyDevices)
    var size: UInt32 = 0
    guard AudioObjectGetPropertyDataSize(1, &a, 0, nil, &size) == 0, size > 0 else { return }
    var ids = [UInt32](repeating: 0, count: Int(size) / 4)
    guard AudioObjectGetPropertyData(1, &a, 0, nil, &size, &ids) == 0 else { return }
    for id in ids {
      var name: Unmanaged<CFString>?
      a = Self.address(kAudioObjectPropertyName)
      size = UInt32(MemoryLayout.size(ofValue: name))
      guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &name) == 0, let name else {
        continue
      }
      let label = name.takeRetainedValue() as String
      for scope in [kAudioDevicePropertyScopeInput, kAudioDevicePropertyScopeOutput] {
        a = Self.address(kAudioDevicePropertyStreams, scope)
        if AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == 0 && size > 0 {
          if scope == kAudioDevicePropertyScopeInput {
            inputs[id] = label
          } else {
            outputs[id] = label
          }
        }
      }
    }
  }
  func set(_ selector: UInt32, _ new: UInt32, mic: Bool = false) -> Bool {
    var value = new
    var a = Self.address(
      selector, mic ? kAudioDevicePropertyScopeInput : kAudioObjectPropertyScopeGlobal)
    return AudioObjectSetPropertyData(mic ? input : 1, &a, 0, nil, 4, &value) == 0
  }
}
