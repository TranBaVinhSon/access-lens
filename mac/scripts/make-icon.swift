// The shield is drawn here because SF Symbols may not be used in an app icon.
import AppKit
import SwiftUI
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else {
  FileHandle.standardError.write(Data("usage: swift make-icon.swift OUT.iconset\n".utf8))
  exit(2)
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

let canvas: CGFloat = 1024
let color = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
  CGColor(
    colorSpace: color,
    components: [CGFloat((hex >> 16) & 0xFF) / 255, CGFloat((hex >> 8) & 0xFF) / 255, CGFloat(hex & 0xFF) / 255, alpha])!
}

func shield() -> CGPath {
  let path = CGMutablePath()
  path.move(to: CGPoint(x: 512, y: 250))
  path.addCurve(to: CGPoint(x: 310, y: 340), control1: CGPoint(x: 452, y: 304), control2: CGPoint(x: 380, y: 334))
  path.addLine(to: CGPoint(x: 310, y: 520))
  path.addCurve(to: CGPoint(x: 512, y: 790), control1: CGPoint(x: 310, y: 654), control2: CGPoint(x: 410, y: 742))
  path.addCurve(to: CGPoint(x: 714, y: 520), control1: CGPoint(x: 614, y: 742), control2: CGPoint(x: 714, y: 654))
  path.addLine(to: CGPoint(x: 714, y: 340))
  path.addCurve(to: CGPoint(x: 512, y: 250), control1: CGPoint(x: 644, y: 334), control2: CGPoint(x: 572, y: 304))
  path.closeSubpath()
  return path
}

func draw(_ context: CGContext, side: CGFloat) {
  let scale = side / canvas
  context.translateBy(x: 0, y: side)
  context.scaleBy(x: scale, y: -scale)

  let plate = RoundedRectangle(cornerRadius: 186, style: .continuous).path(in: CGRect(x: 100, y: 100, width: 824, height: 824)).cgPath
  context.saveGState()
  context.setShadow(offset: CGSize(width: 0, height: -12 * scale), blur: 28 * scale, color: rgb(0x000000, 0.3))
  context.addPath(plate)
  context.setFillColor(rgb(0x0F766E))
  context.fillPath()
  context.restoreGState()

  context.saveGState()
  context.addPath(plate)
  context.clip()
  let gradient = CGGradient(colorsSpace: color, colors: [rgb(0x1AA896), rgb(0x0B5F59)] as CFArray, locations: [0, 1])!
  context.drawLinearGradient(
    gradient, start: CGPoint(x: 300, y: 100), end: CGPoint(x: 724, y: 924), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
  context.restoreGState()

  let outline = shield()
  context.saveGState()
  context.addPath(outline)
  context.clip()
  context.setFillColor(rgb(0xFFFFFF))
  context.fill(CGRect(x: 0, y: 0, width: 512, height: canvas))
  context.setFillColor(rgb(0xFFFFFF, 0.22))
  context.fill(CGRect(x: 512, y: 0, width: 512, height: canvas))
  context.restoreGState()

  context.addPath(outline)
  context.setStrokeColor(rgb(0xFFFFFF))
  context.setLineWidth(40)
  context.setLineJoin(.round)
  context.strokePath()
}

func write(pixels: Int, name: String) throws {
  guard
    let context = CGContext(
      data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0, space: color,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
  else { throw CocoaError(.fileWriteUnknown) }
  context.interpolationQuality = .high
  draw(context, side: CGFloat(pixels))
  let url = folder.appendingPathComponent(name)
  guard let image = context.makeImage(),
    let destination = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
  else { throw CocoaError(.fileWriteUnknown) }
  CGImageDestinationAddImage(destination, image, nil)
  guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
}

for points in [16, 32, 128, 256, 512] {
  try write(pixels: points, name: "icon_\(points)x\(points).png")
  try write(pixels: points * 2, name: "icon_\(points)x\(points)@2x.png")
}
