import AVFoundation
import Foundation
import CoreGraphics
import CoreText
import ImageIO
import AppKit

// Renders a tiny 6s 640x360 demo MP4 (H.264) with on-screen fraction bars,
// plus a JPEG poster frame. No external assets / fonts beyond system ones.
// Usage: swift generate_demo_video.swift [out.mp4] [poster.jpg]
let outMP4 = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "demo_fractions.mp4"
let outPoster = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "demo_fractions_poster.jpg"
let width = 640, height = 360, fps: Int32 = 24, seconds = 6
let writer = try! AVAssetWriter(outputURL: URL(fileURLWithPath: outMP4), fileType: .mp4)
let settings: [String: Any] = [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height]
let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
input.expectsMediaDataInRealTime = false
let attrs: [String: Any] = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA, kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height]
let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attrs)
writer.add(input)
writer.startWriting()
writer.startSession(atSourceTime: .zero)
let colorSpace = CGColorSpaceCreateDeviceRGB()
let drawCtx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
let barColors = [CGColor(srgbRed: 0.93, green: 0.27, blue: 0.17, alpha: 1), CGColor(srgbRed: 0.13, green: 0.77, blue: 0.37, alpha: 1), CGColor(srgbRed: 0.16, green: 0.47, blue: 0.95, alpha: 1)]
let ink = CGColor(srgbRed: 0.11, green: 0.23, blue: 0.54, alpha: 1)

func drawText(_ ctx: CGContext, _ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: CGColor) {
    let attrs: [NSAttributedString.Key: Any] = [.font: CTFontCreateWithName("Helvetica-Bold" as CFString, size, nil), NSAttributedString.Key.foregroundColor: color]
    let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
    ctx.textMatrix = .identity
    ctx.textPosition = CGPoint(x: x, y: y)
    CTLineDraw(line, ctx)
}

for f in 0..<(fps * Int32(seconds)) {
    while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.01) }
    let t = Double(f) / Double(fps)
    drawCtx.setFillColor(CGColor(srgbRed: 0.98, green: 0.97, blue: 0.92, alpha: 1))
    drawCtx.fill(CGRect(x: 0, y: 0, width: width, height: height))
    drawText(drawCtx, "Fractions made easy", 24, 300, 34, ink)
    let labels = ["1/2", "1/4", "3/4"]
    for i in 0..<3 {
        let y = CGFloat(190 - i * 52)
        drawCtx.setStrokeColor(CGColor(srgbRed: 0.3, green: 0.3, blue: 0.3, alpha: 1))
        drawCtx.setLineWidth(2)
        drawCtx.stroke(CGRect(x: 24, y: y, width: 420, height: 28))
        let frac: Double = i == 0 ? 0.5 : (i == 1 ? 0.25 : 0.75)
        let grow = min(1.0, max(0.0, (t - Double(i) * 1.0) / 1.5))
        drawCtx.setFillColor(barColors[i])
        drawCtx.fill(CGRect(x: 24, y: y, width: CGFloat(frac * 420 * grow), height: 28))
        drawText(drawCtx, labels[i], 460, y + 6, 22, ink)
    }
    drawText(drawCtx, "LearnTZ demo - fractions", 24, 18, 16, CGColor(srgbRed: 0.45, green: 0.45, blue: 0.45, alpha: 1))
    let img = drawCtx.makeImage()!
    var pb: CVPixelBuffer?
    CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &pb)
    let buffer = pb!
    CVPixelBufferLockBaseAddress(buffer, [])
    let raw = CVPixelBufferGetBaseAddress(buffer)!.assumingMemoryBound(to: UInt8.self)
    let rowBytes = CVPixelBufferGetBytesPerRow(buffer)
    let imgCtx = CGContext(data: raw, width: width, height: height, bitsPerComponent: 8, bytesPerRow: rowBytes, space: colorSpace, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)!
    imgCtx.saveGState()
    imgCtx.translateBy(x: 0, y: CGFloat(height))
    imgCtx.scaleBy(x: 1, y: -1)
    imgCtx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
    imgCtx.restoreGState()
    CVPixelBufferUnlockBaseAddress(buffer, [])
    adaptor.append(buffer, withPresentationTime: CMTime(value: Int64(f), timescale: fps))
}
input.markAsFinished()
let sem = DispatchSemaphore(value: 0)
writer.finishWriting { sem.signal() }
sem.wait()
print("wrote \(outMP4) status=\(writer.status.rawValue)")

// Poster: re-open and grab the 2s frame as JPEG.
let asset = AVURLAsset(url: URL(fileURLWithPath: outMP4))
let gen = AVAssetImageGenerator(asset: asset)
gen.appliesPreferredTrackTransform = true
gen.requestedTimeToleranceBefore = .zero
gen.requestedTimeToleranceAfter = .zero
let frame = try! gen.copyCGImage(at: CMTime(seconds: 2, preferredTimescale: 600), actualTime: nil)
let destUrl = URL(fileURLWithPath: outPoster)
let dest = CGImageDestinationCreateWithURL(destUrl as CFURL, "public.jpeg" as CFString, 1, nil)!
CGImageDestinationAddImage(dest, frame, nil)
CGImageDestinationFinalize(dest)
print("wrote \(outPoster) \(frame.width)x\(frame.height)")
