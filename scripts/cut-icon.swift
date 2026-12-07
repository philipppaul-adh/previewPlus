// Makes Resources/icon/AppIcon.png from the generated artwork (Resources/icon/AppIcon-source.jpeg):
// cuts the coloured icon out of the grey checkerboard baked into the image and places it on a
// 1024×1024 macOS icon canvas (824 px artwork, Apple's template margin) with a soft shadow.
//   swiftc -O scripts/cut-icon.swift -o "$TMPDIR/cut-icon" && "$TMPDIR/cut-icon" Resources/icon/AppIcon-source.jpeg Resources/icon/AppIcon.png
import AppKit
import CoreImage

let args = CommandLine.arguments
guard args.count == 3, let src = NSImage(contentsOfFile: args[1]),
      let cg = src.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("usage: cut-icon <in> <out.png>")
}
let w = cg.width, h = cg.height
var px = [UInt8](repeating: 0, count: w * h * 4)
let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

// Coloured = part of the icon; the checkerboard and its shadow are grey.
func coloured(_ x: Int, _ y: Int) -> Bool {
    let i = (y * w + x) * 4
    let r = Int(px[i]), g = Int(px[i + 1]), b = Int(px[i + 2])
    return max(r, g, b) - min(r, g, b) > 35
}
// Per row: the leftmost and rightmost coloured pixel. The shape is convex, so fill between.
var mask = [UInt8](repeating: 0, count: w * h)
var minX = w, maxX = 0, minY = h, maxY = 0
for y in 0..<h {
    var l = -1, r = -1
    for x in 0..<w where coloured(x, y) { l = x; break }
    if l < 0 { continue }
    for x in stride(from: w - 1, through: l, by: -1) where coloured(x, y) { r = x; break }
    if r - l < 40 { continue } // stray coloured specks
    for x in l...r { mask[y * w + x] = 255 }
    minX = min(minX, l); maxX = max(maxX, r); minY = min(minY, y); maxY = max(maxY, y)
}
print("icon bounds: x \(minX)–\(maxX), y \(minY)–\(maxY) (\(maxX - minX + 1)×\(maxY - minY + 1))")

// Soften the mask edge a little, then apply it.
let maskProvider = CGDataProvider(data: Data(mask) as CFData)!
let maskImage = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                        space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                        provider: maskProvider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)!
let ci = CIContext()
let blurred = CIImage(cgImage: maskImage).clampedToExtent()
    .applyingGaussianBlur(sigma: 1.2).cropped(to: CGRect(x: 0, y: 0, width: w, height: h))
let soft = ci.createCGImage(blurred, from: blurred.extent, format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())!
// CGImage masks are inverted (white hides), so invert first.
let inverted = ci.createCGImage(CIImage(cgImage: soft).applyingFilter("CIColorInvert"),
                                from: CGRect(x: 0, y: 0, width: w, height: h),
                                format: .L8, colorSpace: CGColorSpaceCreateDeviceGray())!
let invMask = CGImage(maskWidth: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8,
                      bytesPerRow: inverted.bytesPerRow, provider: inverted.dataProvider!,
                      decode: nil, shouldInterpolate: true)!
let masked = cg.masking(invMask)!
// CG's y axis runs upwards; the row scan above used image rows from the top of the bitmap
// context, which CG also stores top-down, so the crop rect is in bitmap coordinates.
let crop = masked.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1))!

let size = 1024, art: CGFloat = 824
let out = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                    space: rgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
out.interpolationQuality = .high
let scale = art / CGFloat(max(crop.width, crop.height))
let dw = CGFloat(crop.width) * scale, dh = CGFloat(crop.height) * scale
let rect = CGRect(x: (CGFloat(size) - dw) / 2, y: (CGFloat(size) - dh) / 2 + 10, width: dw, height: dh)
out.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: CGColor(gray: 0, alpha: 0.3))
out.draw(crop, in: rect)
let rep = NSBitmapImageRep(cgImage: out.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2]))
print("wrote \(args[2])")
