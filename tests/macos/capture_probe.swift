// Observe a named HDMI capture device. No recording, preview, or speaker output.
import AVFoundation
import Foundation
import Darwin

final class CaptureProbe: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, AVCaptureAudioDataOutputSampleBufferDelegate {
    let video = AVCaptureVideoDataOutput()
    let audio = AVCaptureAudioDataOutput()
    let queue = DispatchQueue(label: "veyra.capture.probe")

    struct Timing {
        var count = 0
        var previousPTS = Double.nan
        var audioSampleEnd = Double.nan
        var previousHost = Double.nan
        var gaps = [Double]()

        mutating func record(_ sample: CMSampleBuffer, host: Double) {
            let pts = sample.presentationTimeStamp.seconds
            guard pts.isFinite else { return }
            if previousHost.isFinite { gaps.append(1000 * (host - previousHost)) }
            previousHost = host
            previousPTS = pts
            let duration = sample.duration.seconds
            audioSampleEnd = pts + (duration.isFinite ? max(duration, 0) : 0)
            count += 1
        }

        mutating func percentile95() -> Double {
            defer { gaps.removeAll(keepingCapacity: true) }
            let ordered = gaps.sorted()
            return ordered.isEmpty ? .nan : ordered[Int(Double(ordered.count - 1) * 0.95)]
        }
    }
    var frames = Timing()
    var blocks = Timing()
    var dropped = 0

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) {
        let host = ProcessInfo.processInfo.systemUptime
        if output === video { frames.record(sampleBuffer, host: host) }
        else { blocks.record(sampleBuffer, host: host) }
    }

    func captureOutput(_ output: AVCaptureOutput, didDrop sampleBuffer: CMSampleBuffer,
                       from connection: AVCaptureConnection) { dropped += 1 }
}

func fail(_ text: String) -> Never {
    FileHandle.standardError.write(Data((text + "\n").utf8))
    exit(1)
}

let requestAccess = CommandLine.arguments.last == "--request-access"
let args = requestAccess ? Array(CommandLine.arguments.dropLast()) : CommandLine.arguments
guard args.count == 3, let seconds = Int(args[2]), (1...240).contains(seconds) else {
    fail("Usage: capture_probe 'exact AVFoundation device name' seconds(1–240) [--request-access]")
}
for type: AVMediaType in [.video, .audio] {
    if requestAccess && AVCaptureDevice.authorizationStatus(for: type) == .notDetermined {
        let response = DispatchSemaphore(value: 0)
        AVCaptureDevice.requestAccess(for: type) { _ in response.signal() }
        let deadline = Date().addingTimeInterval(20)
        while response.wait(timeout: .now()) == .timedOut && deadline.timeIntervalSinceNow > 0 {
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
    }
    guard AVCaptureDevice.authorizationStatus(for: type) == .authorized else {
        fail("Camera and Microphone access are required for the Terminal or app that launches this test (\(type.rawValue)).")
    }
}
guard let camera = AVCaptureDevice.devices(for: .video).first(where: { $0.localizedName == args[1] }),
      let microphone = AVCaptureDevice.devices(for: .audio).first(where: { $0.localizedName == args[1] }) else {
    fail("The exact device must be listed as both a video input and an audio input.")
}
if camera.isInUseByAnotherApplication { fail("The selected capture device is in use.") }

let test = CaptureProbe()
let session = AVCaptureSession()
session.beginConfiguration()
do {
    for device in [camera, microphone] {
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { fail("Could not add \(device.localizedName)") }
        session.addInput(input)
    }
    func width(_ format: AVCaptureDevice.Format) -> Int32 { format.formatDescription.dimensions.width }
    let rates = camera.formats.filter {
        width($0) <= 1920 && $0.videoSupportedFrameRateRanges.contains { $0.maxFrameRate >= 59.9 }
    }
    if let format = rates.max(by: { width($0) < width($1) }),
       let range = format.videoSupportedFrameRateRanges.first(where: { $0.maxFrameRate >= 59.9 }) {
        try camera.lockForConfiguration()
        camera.activeFormat = format
        camera.activeVideoMinFrameDuration = range.minFrameDuration
        camera.activeVideoMaxFrameDuration = range.minFrameDuration
        camera.unlockForConfiguration()
    }
} catch { fail(error.localizedDescription) }
test.video.alwaysDiscardsLateVideoFrames = true
test.video.setSampleBufferDelegate(test, queue: test.queue)
test.audio.setSampleBufferDelegate(test, queue: test.queue)
for output in [test.video, test.audio] {
    guard session.canAddOutput(output) else { fail("Could not attach sample buffer output.") }
    session.addOutput(output)
}
session.commitConfiguration()
let start = ProcessInfo.processInfo.systemUptime
session.startRunning()
guard session.isRunning else { fail("Capture session could not start.") }
let size = camera.activeFormat.formatDescription.dimensions
print("device=\(camera.localizedName) width=\(size.width) height=\(size.height)")
var last = start
var lastCount = 0
var previousOffset: Double?
for end in stride(from: min(seconds, 10), through: seconds + 9, by: 10) {
    Thread.sleep(forTimeInterval: max(0, start + Double(min(end, seconds)) - ProcessInfo.processInfo.systemUptime))
    test.queue.sync {
        let now = ProcessInfo.processInfo.systemUptime
        let frameGap = test.frames.percentile95()
        let audioGap = test.blocks.percentile95()
        let offset = 1000 * ((test.frames.previousPTS - test.frames.previousHost) -
                             (test.blocks.audioSampleEnd - test.blocks.previousHost))
        if previousOffset == nil && offset.isFinite { previousOffset = offset }
        print(String(format: "elapsed_s=%.1f frames=%d fps=%.2f blocks=%d dropped=%d video_gap_p95_ms=%.2f audio_gap_p95_ms=%.2f av_callback_offset_ms=%.2f relative_to_first_ms=%.2f",
                     now-start, test.frames.count, Double(test.frames.count-lastCount)/(now-last),
                     test.blocks.count, test.dropped, frameGap, audioGap, offset, offset-(previousOffset ?? offset)))
        fflush(stdout)
        last = now
        lastCount = test.frames.count
    }
}
session.stopRunning()
if test.queue.sync(execute: { test.frames.count == 0 || test.blocks.count == 0 }) {
    fail("Video or audio did not deliver buffers.")
}
