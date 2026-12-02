import AVFoundation
import Flutter
import UIKit

/// A call's PCM output. Flutter method calls and audio notifications share the
/// main queue. Player callbacks rejoin that queue before touching call state.
final class LivePCMOutputChannel {
  private static let sampleRate = 24_000
  private static let channels = 1
  private static let completionTimeout: TimeInterval = 4

  private struct OutputRoute: Equatable {
    let outputUIDs: [String]
    let sampleRate: Double
    let channelCount: Int
    let category: AVAudioSession.Category
    let mode: AVAudioSession.Mode
    let options: AVAudioSession.CategoryOptions

    init(session: AVAudioSession) {
      outputUIDs = session.currentRoute.outputs.map(\.uid)
      sampleRate = session.sampleRate
      channelCount = session.outputNumberOfChannels
      category = session.category
      mode = session.mode
      options = session.categoryOptions
    }
  }

  private final class Output {
    let engine: AVAudioEngine
    let player: AVAudioPlayerNode
    let format: AVAudioFormat
    let route: OutputRoute
    var scheduledBuffers: UInt64 = 0
    var playedBuffers: UInt64 = 0

    init(engine: AVAudioEngine, player: AVAudioPlayerNode, format: AVAudioFormat, route: OutputRoute) {
      self.engine = engine
      self.player = player
      self.format = format
      self.route = route
    }
  }

  private struct CompletionWait {
    let target: UInt64
    let result: FlutterResult
  }

  private struct StartWait {
    let id: UUID
    let result: FlutterResult
  }

  private let channel: FlutterMethodChannel
  private let session = AVAudioSession.sharedInstance()
  private var observers: [NSObjectProtocol] = []
  private var output: Output?
  private var prepared = false
  private var interrupted = false
  private var completionInvalidated = false
  private var startWait: StartWait?
  private var waits: [UUID: CompletionWait] = [:]

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(
      name: "com.harukoto.app/live_pcm_output",
      binaryMessenger: messenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else {
        result(FlutterMethodNotImplemented)
        return
      }
      self.handle(call, result: result)
    }

    observe(AVAudioSession.routeChangeNotification, object: session) { [weak self] note in
      guard let self, let output = self.output else { return }
      let reason = (note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt)
        .flatMap(AVAudioSession.RouteChangeReason.init(rawValue:))
      // Category setup can post a notification after prepare has captured the
      // new state. Hardware route events must still retire an in-flight buffer
      // even if the session has already returned to the same route.
      if reason != .categoryChange || !self.isUsable(output) {
        self.invalidateOutput()
      }
    }
    observe(AVAudioSession.interruptionNotification, object: session) { [weak self] note in
      guard let self,
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
            let type = AVAudioSession.InterruptionType(rawValue: raw)
      else { return }
      self.interrupted = type == .began
      if self.interrupted { self.invalidateOutput() }
    }
    observe(.AVAudioEngineConfigurationChange) { [weak self] note in
      guard let self, let engine = note.object as? AVAudioEngine,
            self.output?.engine === engine else { return }
      self.invalidateOutput()
    }
    observe(AVAudioSession.mediaServicesWereLostNotification, object: session) { [weak self] _ in
      self?.interrupted = true
      self?.invalidateOutput()
    }
    observe(AVAudioSession.mediaServicesWereResetNotification, object: session) { [weak self] _ in
      self?.interrupted = false
      self?.invalidateOutput()
    }
    observe(UIApplication.willResignActiveNotification) { [weak self] _ in
      self?.invalidateOutput()
    }
  }

  deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
    channel.setMethodCallHandler(nil)
    release()
  }

  private func observe(
    _ name: Notification.Name,
    object: AnyObject? = nil,
    handler: @escaping (Notification) -> Void
  ) {
    observers.append(NotificationCenter.default.addObserver(
      forName: name,
      object: object,
      queue: .main,
      using: handler
    ))
  }

  private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "prepare":
      guard let args = call.arguments as? [String: Any],
            args["sampleRate"] as? Int == Self.sampleRate,
            args["channelCount"] as? Int == Self.channels else {
        result(false)
        return
      }
      result(prepare())
    case "feed":
      guard let data = (call.arguments as? FlutterStandardTypedData)?.data else {
        invalidateCompletion()
        result(false)
        return
      }
      result(feed(data))
    case "playbackCompleted":
      waitForPlayback(result)
    case "playbackStarted":
      waitForPlaybackStart(result)
    case "release":
      release()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private var canPlay: Bool {
    !interrupted && UIApplication.shared.applicationState == .active
  }

  private func prepare() -> Bool {
    release()
    guard UIApplication.shared.applicationState == .active else { return false }
    do {
      // Match the existing playback setup before recording. Keep an existing
      // playAndRecord session so a recorder owning it can retain its routing.
      if session.category != .playback && session.category != .playAndRecord {
        try session.setCategory(.playback)
      }
      guard let output = try makeOutput() else { return false }
      self.output = output
      interrupted = false
      prepared = true
      completionInvalidated = false
      return true
    } catch {
      return false
    }
  }

  private func makeOutput() throws -> Output? {
    try session.setActive(true)
    guard let format = AVAudioFormat(
      standardFormatWithSampleRate: Double(Self.sampleRate),
      channels: AVAudioChannelCount(Self.channels)
    ) else { return nil }

    let engine = AVAudioEngine()
    let hardwareFormat = engine.outputNode.outputFormat(forBus: 0)
    guard hardwareFormat.sampleRate > 0, hardwareFormat.channelCount > 0 else { return nil }
    let player = AVAudioPlayerNode()
    engine.attach(player)
    engine.connect(player, to: engine.mainMixerNode, format: format)
    try engine.start()
    return Output(
      engine: engine,
      player: player,
      format: format,
      route: OutputRoute(session: session)
    )
  }

  private func isUsable(_ output: Output) -> Bool {
    canPlay && output.engine.isRunning && output.route == OutputRoute(session: session)
  }

  private func feed(_ data: Data) -> Bool {
    guard prepared, canPlay else {
      invalidateCompletion()
      return false
    }
    if let output, !isUsable(output) { invalidateOutput() }
    // A route/configuration change can stop the engine. Later audio may still
    // play on the new route, but the call no longer has proof of a full greeting.
    if output == nil {
      do {
        output = try makeOutput()
      } catch {
        invalidateCompletion()
        return false
      }
    }
    guard let output, !data.isEmpty, data.count.isMultiple(of: 2),
          let count = AVAudioFrameCount(exactly: data.count / 2),
          let buffer = AVAudioPCMBuffer(pcmFormat: output.format, frameCapacity: count),
          let samples = buffer.floatChannelData?[0] else {
      invalidateCompletion()
      return false
    }

    buffer.frameLength = count
    data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
      for frame in 0..<Int(count) {
        let offset = frame * 2
        let bits = UInt16(bytes[offset]) | (UInt16(bytes[offset + 1]) << 8)
        samples[frame] = Float(Int16(bitPattern: bits)) / 32_768
      }
    }

    output.scheduledBuffers += 1
    let number = output.scheduledBuffers
    output.player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) {
      [weak self, weak output] type in
      guard type == .dataPlayedBack else { return }
      DispatchQueue.main.async {
        guard let self, let output, self.output === output else { return }
        // Checking the route and engine also handles callbacks delivered
        // before the corresponding AVAudioSession notification.
        guard self.isUsable(output), output.player.isPlaying else {
          self.invalidateOutput()
          return
        }
        output.playedBuffers = max(output.playedBuffers, number)
        self.completePlaybackWaits(using: output.playedBuffers)
      }
    }
    if !output.player.isPlaying { output.player.play() }
    return true
  }

  private func waitForPlayback(_ result: @escaping FlutterResult) {
    guard let output, isUsable(output), !completionInvalidated, output.scheduledBuffers > 0,
          !output.route.outputUIDs.isEmpty, output.player.isPlaying else {
      result(false)
      return
    }
    let target = output.scheduledBuffers
    if output.playedBuffers >= target {
      result(true)
      return
    }
    let id = UUID()
    waits[id] = CompletionWait(target: target, result: result)
    DispatchQueue.main.asyncAfter(deadline: .now() + Self.completionTimeout) { [weak self] in
      self?.waits.removeValue(forKey: id)?.result(false)
    }
  }

  private func waitForPlaybackStart(_ result: @escaping FlutterResult) {
    guard let output, isUsable(output), !completionInvalidated,
          !output.route.outputUIDs.isEmpty else {
      result(false)
      return
    }
    finishStartWait(false)
    let id = UUID()
    startWait = StartWait(id: id, result: result)
    pollPlaybackStart(output, id: id, deadline: .now() + Self.completionTimeout)
  }

  private func pollPlaybackStart(_ output: Output, id: UUID, deadline: DispatchTime) {
    guard startWait?.id == id else { return }
    guard self.output === output, isUsable(output), !completionInvalidated,
          DispatchTime.now() < deadline else {
      finishStartWait(false)
      return
    }
    // A scheduled buffer alone does not establish that the engine rendered it.
    if output.scheduledBuffers > 0, output.player.isPlaying,
       let renderTime = output.player.lastRenderTime,
       let playerTime = output.player.playerTime(forNodeTime: renderTime),
       playerTime.isSampleTimeValid, playerTime.sampleTime > 0 {
      finishStartWait(true)
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(20)) { [weak self, weak output] in
      guard let self, let output else { return }
      self.pollPlaybackStart(output, id: id, deadline: deadline)
    }
  }

  private func finishStartWait(_ started: Bool) {
    let pending = startWait
    startWait = nil
    pending?.result(started)
  }

  private func completePlaybackWaits(using played: UInt64) {
    guard !completionInvalidated else { return }
    let completed = waits.filter { $0.value.target <= played }.keys
    for id in completed { waits.removeValue(forKey: id)?.result(true) }
  }

  private func invalidateCompletion() {
    completionInvalidated = true
    finishStartWait(false)
    let pending = waits
    waits.removeAll()
    for wait in pending.values { wait.result(false) }
  }

  private func invalidateOutput() {
    let retiring = output
    output = nil
    finishStartWait(false)
    if retiring?.scheduledBuffers ?? 0 > 0 { invalidateCompletion() }
    // stop() can deliver .dataPlayedBack for unplayed buffers. Clear the
    // current output first so their queued callbacks cannot acknowledge them.
    retiring?.player.stop()
    retiring?.engine.stop()
  }

  private func release() {
    prepared = false
    invalidateCompletion()
    invalidateOutput()
    // The recorder can still own the shared AVAudioSession while ending.
  }
}
