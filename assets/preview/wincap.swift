// Records the Rex window whose title contains TITLE to a ProRes movie at the
// display's 2x scale, until SIGINT or SIGTERM. Usage: wincap TITLE OUT.mov [FPS]
//
// It records the window's whole display cut down to the window, so what
// surrounds the rounded corners comes along: capturing the window itself would
// swap its close and zoom buttons for macOS's screen-sharing badge. Rex stops
// drawing a covered window, so the window must sit uncovered.

import AVFoundation
import AppKit
import ScreenCaptureKit

let args = CommandLine.arguments
guard args.count >= 3 else {
  FileHandle.standardError.write("usage: wincap TITLE OUT.mov [FPS]\n".data(using: .utf8)!)
  exit(2)
}
let title = args[1]
let output = URL(fileURLWithPath: args[2])
let fps = Int32(args.count > 3 ? args[3] : "30") ?? 30

final class Recorder: NSObject, SCStreamOutput {
  let writer: AVAssetWriter
  let input: AVAssetWriterInput
  var started = false

  init(url: URL, width: Int, height: Int) throws {
    try? FileManager.default.removeItem(at: url)
    writer = try AVAssetWriter(outputURL: url, fileType: .mov)
    input = AVAssetWriterInput(
      mediaType: .video,
      outputSettings: [
        AVVideoCodecKey: AVVideoCodecType.proRes4444,
        AVVideoWidthKey: width,
        AVVideoHeightKey: height,
      ])
    input.expectsMediaDataInRealTime = true
    writer.add(input)
    writer.startWriting()
  }

  func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
    // Frames that repeat the previous one arrive with no image to write.
    guard type == .screen, buffer.isValid,
      let attachments = CMSampleBufferGetSampleAttachmentsArray(buffer, createIfNecessary: false)
        as? [[SCStreamFrameInfo: Any]],
      let raw = attachments.first?[.status] as? Int, SCFrameStatus(rawValue: raw) == .complete
    else { return }
    if !started {
      writer.startSession(atSourceTime: buffer.presentationTimeStamp)
      started = true
      print("recording")
      fflush(stdout)
    }
    if input.isReadyForMoreMediaData { input.append(buffer) }
  }

  func finish() async {
    input.markAsFinished()
    // Holds the last frame until now, so a still ending isn't cut short.
    writer.endSession(atSourceTime: CMClockGetTime(CMClockGetHostTimeClock()))
    await writer.finishWriting()
  }
}

func fail(_ message: String) -> Never {
  FileHandle.standardError.write("wincap: \(message)\n".data(using: .utf8)!)
  exit(1)
}

// Connects to the window server, which ScreenCaptureKit assumes has happened.
_ = NSApplication.shared

var session: (stream: SCStream, recorder: Recorder)?

Task {
  do {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
    guard
      let window = content.windows.first(where: {
        $0.owningApplication?.bundleIdentifier == "com.superlogical.rex" && ($0.title ?? "").contains(title)
      })
    else { fail("no Rex window titled *\(title)*") }
    // Recording the main display would take in whatever covers the window there.
    guard
      let display = content.displays.first(where: { $0.frame.contains(window.frame) }),
      display.displayID != CGMainDisplayID()
    else { fail("the window isn't wholly on a display of its own") }

    let filter = SCContentFilter(display: display, excludingWindows: [])
    let config = SCStreamConfiguration()
    config.sourceRect = window.frame.offsetBy(dx: -display.frame.minX, dy: -display.frame.minY)
    config.width = Int(window.frame.width * CGFloat(filter.pointPixelScale))
    config.height = Int(window.frame.height * CGFloat(filter.pointPixelScale))
    config.pixelFormat = kCVPixelFormatType_32BGRA
    config.showsCursor = false
    config.minimumFrameInterval = CMTime(value: 1, timescale: fps)
    config.queueDepth = 8

    let recorder = try Recorder(url: output, width: config.width, height: config.height)
    let stream = SCStream(filter: filter, configuration: config, delegate: nil)
    try stream.addStreamOutput(recorder, type: .screen, sampleHandlerQueue: DispatchQueue(label: "wincap"))
    try await stream.startCapture()
    session = (stream, recorder)
  } catch {
    fail("\(error)")
  }
}

signal(SIGINT, SIG_IGN)
signal(SIGTERM, SIG_IGN)
let sources = [SIGINT, SIGTERM].map { sig in
  let source = DispatchSource.makeSignalSource(signal: sig, queue: .main)
  source.setEventHandler {
    Task {
      guard let (stream, recorder) = session else { exit(1) }
      try? await stream.stopCapture()
      await recorder.finish()
      exit(0)
    }
  }
  source.resume()
  return source
}
withExtendedLifetime(sources) { dispatchMain() }
