import Foundation
import Vision
import CoreImage
import AppKit

// Usage: cutout-batch <inDir> <outDir> [first] [last]
let args = CommandLine.arguments
guard args.count >= 3 else {
    FileHandle.standardError.write("usage: cutout-batch inDir outDir [first] [last]\n".data(using: .utf8)!)
    exit(64)
}
let inDir = URL(fileURLWithPath: args[1])
let outDir = URL(fileURLWithPath: args[2])
let first = args.count > 3 ? Int(args[3]) ?? 0 : 0
let last = args.count > 4 ? Int(args[4]) ?? Int.max : Int.max
try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let files = (try? FileManager.default.contentsOfDirectory(at: inDir, includingPropertiesForKeys: nil))?
    .filter { $0.pathExtension.lowercased() == "png" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent } ?? []
let ctx = CIContext(options: [.useSoftwareRenderer: false])
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let transparent = CIImage(color: CIColor(red: 0, green: 0, blue: 0, alpha: 0))
var ok = 0, fail = 0
let t0 = Date()
for (idx, file) in files.enumerated() {
    if idx < first || idx > last { continue }
    let outURL = outDir.appendingPathComponent(file.lastPathComponent)
    autoreleasepool {
        guard let nsImage = NSImage(contentsOf: file),
              let cg = nsImage.cgImage(forProposedRect: nil, context: nil, hints: nil) else { fail += 1; return }
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        do {
            try handler.perform([request])
            if let result = request.results?.first {
                let maskBuffer = try result.generateScaledMaskForImage(forInstances: result.allInstances, from: handler)
                let maskImage = CIImage(cvPixelBuffer: maskBuffer)
                let input = CIImage(cgImage: cg)
                let blend = input.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputBackgroundImageKey: transparent.cropped(to: input.extent),
                    kCIInputMaskImageKey: maskImage
                ])
                try ctx.writePNGRepresentation(of: blend, to: outURL, format: .RGBA8, colorSpace: cs)
                ok += 1
            } else {
                // fallback: keep whole frame (will be trimmed by bbox)
                try ctx.writePNGRepresentation(of: CIImage(cgImage: cg), to: outURL, format: .RGBA8, colorSpace: cs)
                fail += 1
            }
        } catch {
            FileHandle.standardError.write("\(file.lastPathComponent): \(error)\n".data(using: .utf8)!)
            fail += 1
        }
    }
    if idx % 20 == 0 {
        let dt = Date().timeIntervalSince(t0)
        FileHandle.standardError.write("\(idx+1)/\(files.count) ok=\(ok) fail=\(fail) \(String(format: "%.2f", dt))s\n".data(using: .utf8)!)
    }
}
FileHandle.standardError.write("done ok=\(ok) fail=\(fail) \(String(format: "%.1f", Date().timeIntervalSince(t0)))s\n".data(using: .utf8)!)
