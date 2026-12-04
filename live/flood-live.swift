// Glass Flood Live: listens to what Spotify plays and tells the theme the
// moment a bass hit or a smaller hit lands, so the visualizer flashes on the
// sound itself instead of guessing from Spotify's song analysis.
//
// It taps Spotify's audio only (never the microphone, never other apps), keeps
// nothing, and only listens while the theme is connected, which it is only
// while music plays with the visualizer on. Hits go out on a WebSocket bound to
// this Mac alone (127.0.0.1) and only Spotify's own page may connect.
import AudioToolbox
import CoreAudio
import Foundation
import Network

let PORT: UInt16 = 47873
let ORIGIN = "https://xpui.app.spotify.com"
let work = DispatchQueue(label: "flood.live") // everything except the audio callback runs here

func log(_ text: String) { FileHandle.standardError.write((text + "\n").data(using: .utf8)!) }

// ---- Core Audio helpers -----------------------------------------------------
let system = AudioObjectID(kAudioObjectSystemObject)
func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
  AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
}
func read<T>(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector, into value: inout T) -> Bool {
  var a = address(selector)
  var size = UInt32(MemoryLayout<T>.size)
  return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr
}
func objects(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> [AudioObjectID] {
  var a = address(selector)
  var size: UInt32 = 0
  guard AudioObjectGetPropertyDataSize(id, &a, 0, nil, &size) == noErr else { return [] }
  var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
  guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &ids) == noErr else { return [] }
  return ids
}
func text(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String {
  var value: Unmanaged<CFString>?
  return read(id, selector, into: &value) ? (value?.takeRetainedValue() as String?) ?? "" : ""
}
var timebase = mach_timebase_info_data_t()
mach_timebase_info(&timebase)
func seconds(host: UInt64) -> Double { Double(host) * Double(timebase.numer) / Double(timebase.denom) / 1e9 }
// The wall clock minus the audio clock, so a hit's time means the same thing in the page.
let wallOffset = Date().timeIntervalSince1970 - seconds(host: mach_absolute_time())

// ---- Hit detection ----------------------------------------------------------
// A second-order filter section; two in a row make each band's edge steep.
struct Biquad {
  var b0 = 0.0, b1 = 0.0, b2 = 0.0, a1 = 0.0, a2 = 0.0, z1 = 0.0, z2 = 0.0
  init(lowpass: Bool, cutoff: Double, rate: Double) {
    let w = 2 * Double.pi * cutoff / rate
    let alpha = sin(w) / (2 * 0.7071), c = cos(w), a0 = 1 + alpha
    if lowpass { b0 = (1 - c) / 2 / a0; b1 = (1 - c) / a0; b2 = b0 } else { b0 = (1 + c) / 2 / a0; b1 = -(1 + c) / a0; b2 = b0 }
    a1 = -2 * c / a0
    a2 = (1 - alpha) / a0
  }
  mutating func run(_ x: Double) -> Double {
    let y = b0 * x + z1
    z1 = b1 * x - a1 * y + z2
    z2 = b2 * x - a2 * y
    return y
  }
}
// One band (bass, or the top end). Measures its level every 5 ms and reports a
// hit when the level jumps well above where it sat over the last 45 ms, while
// close to as loud as that band has recently been.
struct Band {
  var first: Biquad, second: Biquad
  let jump: Double // dB the level must rise by
  let near: Double // dB below the recent peak it may be
  let rest: Double // seconds before the next hit can count
  let quiet: Double // dBFS below which nothing counts, so a silent stretch can't make a faint bump look like a hit
  var energy = 0.0, recent = [Double](repeating: -120, count: 9), peak = -120.0, lastHit = -1.0
  mutating func feed(_ x: Double) { let y = second.run(first.run(x)); energy += y * y }
  // Called at the end of each 5 ms hop; returns the hit's strength (0 to 1) or nil.
  mutating func close(count: Int, at time: Double) -> Double? {
    let level = 10 * log10(energy / Double(count) + 1e-12)
    energy = 0
    let floor = recent.min()!
    recent.removeFirst()
    recent.append(level)
    peak = max(level, peak - 0.01) // the peak forgets 2 dB a second
    let rise = level - floor
    guard rise >= jump, level >= peak - near, level > quiet, time - lastHit >= rest else { return nil }
    lastHit = time
    return min(1, 0.45 + 0.55 * (rise - jump) / 20) * (1 - 0.4 * (peak - level) / near)
  }
}
struct Detector {
  var bass: Band, top: Band
  let hop: Int
  var filled = 0, lastBass = -1.0
  init(rate: Double) {
    bass = Band(first: Biquad(lowpass: true, cutoff: 110, rate: rate), second: Biquad(lowpass: true, cutoff: 110, rate: rate), jump: 10, near: 9, rest: 0.2, quiet: -42)
    top = Band(first: Biquad(lowpass: false, cutoff: 5000, rate: rate), second: Biquad(lowpass: false, cutoff: 5000, rate: rate), jump: 12, near: 10, rest: 0.3, quiet: -60)
    hop = Int(rate / 200)
  }
  // `time` is the wall-clock time of this sample; emits ("b" or "h", time, strength).
  mutating func feed(_ x: Double, at time: Double, emit: (String, Double, Double) -> Void) {
    bass.feed(x)
    top.feed(x)
    filled += 1
    guard filled == hop else { return }
    filled = 0
    if let v = bass.close(count: hop, at: time) { lastBass = time; emit("b", time, v) }
    // A kick's click is in the top end too: don't also count it as a small hit.
    if let v = top.close(count: hop, at: time), time - lastBass > 0.05 { emit("h", time, v) }
  }
}

// ---- Capture: Spotify's audio only ------------------------------------------
final class Capture {
  private var tap = AudioObjectID(kAudioObjectUnknown), device = AudioObjectID(kAudioObjectUnknown)
  private var proc: AudioDeviceIOProcID?
  private let audio = DispatchQueue(label: "flood.live.audio")
  private var running: Bool { proc != nil }
  let emit: (String, Double, Double) -> Void
  init(emit: @escaping (String, Double, Double) -> Void) { self.emit = emit }

  func start() {
    guard !running else { return }
    let spotify = objects(system, kAudioHardwarePropertyProcessObjectList).filter { text($0, kAudioProcessPropertyBundleID).hasPrefix("com.spotify.client") }
    guard !spotify.isEmpty else { return log("Spotify isn't running; waiting for it") }
    var output = AudioObjectID(0)
    guard read(system, kAudioHardwarePropertyDefaultSystemOutputDevice, into: &output) else { return log("no output device") }
    let outputUID = text(output, kAudioDevicePropertyDeviceUID)

    let description = CATapDescription(stereoMixdownOfProcesses: spotify)
    description.uuid = UUID()
    description.isPrivate = true
    description.muteBehavior = .unmuted
    guard AudioHardwareCreateProcessTap(description, &tap) == noErr else { return log("couldn't tap Spotify's audio (is audio recording allowed for Glass Flood Live?)") }
    var format = AudioStreamBasicDescription()
    guard read(tap, kAudioTapPropertyFormat, into: &format), format.mFormatFlags & kAudioFormatFlagIsFloat != 0 else { stop(); return log("unexpected audio format") }
    // The tap is read through a private device made just for it.
    let aggregate: [String: Any] = [
      kAudioAggregateDeviceNameKey: "Glass Flood Live", kAudioAggregateDeviceUIDKey: UUID().uuidString,
      kAudioAggregateDeviceIsPrivateKey: true, kAudioAggregateDeviceIsStackedKey: false, kAudioAggregateDeviceTapAutoStartKey: true,
      kAudioAggregateDeviceMainSubDeviceKey: outputUID, kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputUID]],
      kAudioAggregateDeviceTapListKey: [[kAudioSubTapUIDKey: description.uuid.uuidString, kAudioSubTapDriftCompensationKey: true]],
    ]
    guard AudioHardwareCreateAggregateDevice(aggregate as CFDictionary, &device) == noErr else { stop(); return log("couldn't open the tap") }

    let rate = format.mSampleRate, channels = Int(format.mChannelsPerFrame)
    var detector = Detector(rate: rate)
    let emit = self.emit
    let made = AudioDeviceCreateIOProcIDWithBlock(&proc, device, audio) { _, input, when, _, _ in
      let start = seconds(host: when.pointee.mHostTime) + wallOffset
      let buffers = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: input))
      guard let first = buffers.first, let data = first.mData else { return }
      let samples = data.assumingMemoryBound(to: Float.self)
      // Interleaved: one buffer holding every channel. Otherwise the first channel is enough.
      let step = buffers.count == 1 ? channels : 1
      let frames = Int(first.mDataByteSize) / 4 / step
      for i in 0..<frames {
        var x = Double(samples[i * step])
        if step > 1 { x = (x + Double(samples[i * step + 1])) / 2 }
        detector.feed(x, at: start + Double(i) / rate, emit: emit)
      }
    }
    guard made == noErr, AudioDeviceStart(device, proc) == noErr else { stop(); return log("couldn't start listening") }
    log("listening to Spotify")
  }

  func stop() {
    if let proc { AudioDeviceStop(device, proc); AudioDeviceDestroyIOProcID(device, proc); log("stopped listening") }
    proc = nil
    if device != kAudioObjectUnknown { AudioHardwareDestroyAggregateDevice(device); device = AudioObjectID(kAudioObjectUnknown) }
    if tap != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tap); tap = AudioObjectID(kAudioObjectUnknown) }
  }
}

// ---- The theme's connection -------------------------------------------------
var clients: [ObjectIdentifier: NWConnection] = [:]
let capture = Capture { kind, time, strength in
  let message = String(format: "{\"k\":\"%@\",\"t\":%.1f,\"v\":%.2f}", kind, time * 1000, strength).data(using: .utf8)!
  work.async {
    let context = NWConnection.ContentContext(identifier: "hit", metadata: [NWProtocolWebSocket.Metadata(opcode: .text)])
    for client in clients.values { client.send(content: message, contentContext: context, completion: .idempotent) }
  }
}
// Listen only while someone is there to tell. Starting can wait on macOS asking
// for permission, so it has its own queue and never holds up a connection.
let tapping = DispatchQueue(label: "flood.live.tap")
func match(afresh: Bool = false) {
  let wanted = !clients.isEmpty
  tapping.async {
    if afresh || !wanted { capture.stop() }
    if wanted { capture.start() }
  }
}
// Spotify quitting or relaunching, or the speakers changing, means tapping afresh.
for selector in [kAudioHardwarePropertyProcessObjectList, kAudioHardwarePropertyDefaultSystemOutputDevice] {
  var a = address(selector)
  AudioObjectAddPropertyListenerBlock(system, &a, work) { _, _ in
    match(afresh: selector == kAudioHardwarePropertyDefaultSystemOutputDevice)
  }
}

func receive(_ connection: NWConnection) {
  connection.receiveMessage { _, _, _, error in
    if error != nil { return connection.cancel() }
    receive(connection) // the theme sends nothing; this only notices it leaving
  }
}
let websocket = NWProtocolWebSocket.Options()
websocket.autoReplyPing = true
websocket.setClientRequestHandler(work) { _, headers in
  let origin = headers.first { $0.name.lowercased() == "origin" }?.value
  return NWProtocolWebSocket.Response(status: origin == ORIGIN ? .accept : .reject, subprotocol: nil)
}
let parameters = NWParameters.tcp
parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: PORT)!)
parameters.allowLocalEndpointReuse = true
parameters.defaultProtocolStack.applicationProtocols.insert(websocket, at: 0)
let listener = try NWListener(using: parameters)
listener.newConnectionHandler = { connection in
  let id = ObjectIdentifier(connection)
  connection.stateUpdateHandler = { state in
    switch state {
    case .ready: clients[id] = connection; match(); receive(connection)
    case .failed, .cancelled: clients[id] = nil; match()
    default: break
    }
  }
  connection.start(queue: work)
}
listener.stateUpdateHandler = { state in
  if case .failed(let error) = state { log("can't listen on port \(PORT): \(error)"); exit(1) }
}
listener.start(queue: work)
log("Glass Flood Live ready on 127.0.0.1:\(PORT)")
dispatchMain()
