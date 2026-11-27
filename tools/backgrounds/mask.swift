import Foundation
import Vision
import CoreImage
import AppKit

// usage: mask <in.jpg> <out_mask.png>  — foreground (people + held objects) mask, full resolution.
let args = CommandLine.arguments
let url = URL(fileURLWithPath: args[1])
guard let ci = CIImage(contentsOf: url) else { fatalError("load") }
let handler = VNImageRequestHandler(ciImage: ci)
let req = VNGeneratePersonSegmentationRequest()
req.qualityLevel = .accurate
req.outputPixelFormat = kCVPixelFormatType_OneComponent8
try handler.perform([req])
guard let buf = req.results?.first?.pixelBuffer else { fatalError("no mask") }
var m = CIImage(cvPixelBuffer: buf)
m = m.transformed(by: CGAffineTransform(scaleX: ci.extent.width / m.extent.width, y: ci.extent.height / m.extent.height))
let ctx = CIContext()
let cs = CGColorSpace(name: CGColorSpace.linearGray)!
try ctx.writePNGRepresentation(of: m, to: URL(fileURLWithPath: args[2]), format: .L8, colorSpace: cs)
print("ok", ci.extent)
