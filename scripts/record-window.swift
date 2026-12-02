// Records one app's main window, and nothing else on screen: no other windows, menu bar, notifications or pointer.
//   swift scripts/record-window.swift "<app name>" <out.mov>
// Waits for the window, prints "Recording started" to stderr, and stops cleanly on SIGINT or SIGTERM.
// Run by scripts/store-preview.sh mac. Needs Screen Recording allowed for the app that runs it.
import AppKit
import AVFoundation
import ScreenCaptureKit

// Connects this command-line tool to the window server, which ScreenCaptureKit needs.
_ = NSApplication.shared

let appName = CommandLine.arguments[1]
let output = URL(fileURLWithPath: CommandLine.arguments[2])

final class Finish: NSObject, SCRecordingOutputDelegate {
    func recordingOutputDidFinishRecording(_ recordingOutput: SCRecordingOutput) { exit(0) }
    func recordingOutput(_ recordingOutput: SCRecordingOutput, didFailWithError error: Error) {
        FileHandle.standardError.write(Data("❌ \(error.localizedDescription)\n".utf8))
        exit(1)
    }
}

var window: SCWindow?
while window == nil {
    let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
    window = content.windows.first { $0.owningApplication?.applicationName == appName && $0.frame.width >= 800 }
    if window == nil { try await Task.sleep(for: .milliseconds(200)) }
}

let config = SCStreamConfiguration()
config.width = Int(window!.frame.width * 2)
config.height = Int(window!.frame.height * 2)
config.showsCursor = false
config.ignoreShadowsSingleWindow = true
config.minimumFrameInterval = CMTime(value: 1, timescale: 30)
let recording = SCRecordingOutputConfiguration()
recording.outputURL = output
recording.outputFileType = .mov
recording.videoCodecType = .h264

let finish = Finish()
let stream = SCStream(filter: SCContentFilter(desktopIndependentWindow: window!), configuration: config, delegate: nil)
try stream.addRecordingOutput(SCRecordingOutput(configuration: recording, delegate: finish))
try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
    stream.startCapture { error in if let error { done.resume(throwing: error) } else { done.resume() } }
}
FileHandle.standardError.write(Data("Recording started\n".utf8))

for sig in [SIGINT, SIGTERM] { signal(sig, SIG_IGN) }
let stops = [SIGINT, SIGTERM].map { DispatchSource.makeSignalSource(signal: $0, queue: .main) }
for source in stops {
    source.setEventHandler { stream.stopCapture { _ in } }
    source.resume()
}
try await Task.sleep(for: .seconds(1800))
