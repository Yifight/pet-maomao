import Foundation
import Vision
import CoreImage
import AppKit

// Usage: cutout <input.png> <output.png> [maxSide]
let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write("usage: cutout in.png out.png\n".data(using: .utf8)!)
    exit(64)
}
let inURL = URL(fileURLWithPath: args[1])
let outURL = URL(fileURLWithPath: args[2])
guard let nsImage = NSImage(contentsOf: inURL),
      let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    FileHandle.standardError.write("cannot read image\n".data(using: .utf8)!)
    exit(1)
}
let handler = VNImageRequestHandler(cgImage: cg, options: [:])
let request = VNGenerateForegroundInstanceMaskRequest()
do {
    try handler.perform([request])
} catch {
    FileHandle.standardError.write("vision error: \(error)\n".data(using: .utf8)!)
    exit(2)
}
guard let result = request.results?.first else {
    FileHandle.standardError.write("no foreground instance\n".data(using: .utf8)!)
    exit(3)
}
do {
    let maskBuffer = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
    let maskImage = CIImage(cvPixelBuffer: maskBuffer)
    let input = CIImage(cgImage: cg)
    let clear = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0)).cropped(to: input.extent)
    let blend = input.applyingFilter("CIBlendWithMask", parameters: [
        kCIInputBackgroundImageKey: clear,
        kCIInputMaskImageKey: maskImage
    ])
    let ctx = CIContext(options: [.useSoftwareRenderer: false])
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    try ctx.writePNGRepresentation(of: blend, to: outURL, format: .RGBA8, colorSpace: cs)
    exit(0)
} catch {
    FileHandle.standardError.write("mask error: \(error)\n".data(using: .utf8)!)
    exit(4)
}
