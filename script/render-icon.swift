// From the repository root, run swift script/render-icon.swift on macOS.
import AppKit

let disk = FileManager.default
let root = URL(fileURLWithPath: disk.currentDirectoryPath)
let assets = root.appendingPathComponent("app/Assets")
let folder = root.appendingPathComponent("build/Mitra.iconset")
for directory in [assets, folder] {
    try disk.createDirectory(at: directory, withIntermediateDirectories: true)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    let rgb = [16,8,0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: rgb + [a])!
}
func gradient(_ colors: [CGColor]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
}
func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x:x,y:y) }
func render(_ n: Int) throws -> Data {
    let ctx = CGContext(data: nil, width:n,height:n,bitsPerComponent:8,bytesPerRow:0,
                        space:space,bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let scale = CGFloat(n)/1024
    ctx.scaleBy(x:scale,y:scale)
    func linear(_ colors: [Int], _ a: CGPoint, _ b: CGPoint) {
        ctx.drawLinearGradient(gradient(colors.map { color($0) }),start:a,end:b,
                               options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
    }
    func glow(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat, _ tint: Int, _ alpha: CGFloat) {
        ctx.drawRadialGradient(gradient([color(tint,alpha),color(tint,0)]),startCenter:point(x,y),
                               startRadius:0,endCenter:point(x,y),endRadius:radius,options:[])
    }
    let tile = CGPath(roundedRect:CGRect(x:100,y:100,width:824,height:824),
                      cornerWidth:192,cornerHeight:192,transform:nil)
    ctx.saveGState()
    ctx.setShadow(offset:CGSize(width:0,height:-14*scale),blur:24*scale,color:color(0,0.34))
    ctx.addPath(tile)
    ctx.setFillColor(color(0x17161B))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(tile)
    ctx.clip()
    linear([0x433E43,0x242227,0x121216,0x1F181A],point(300,914),point(686,65))
    glow(440,450,416,0xD96636,0.18)
    glow(320,1000,474,0xFFF0ED,0.11)
    ctx.addPath(tile)
    ctx.setStrokeColor(color(0xFFFFFF,0.14))
    ctx.setLineWidth(8)
    ctx.strokePath()
    ctx.translateBy(x:512,y:512)
    // Each lobe has a soft tip and a continuous shoulder.
    let mark = CGMutablePath()
    mark.move(to:point(-30,294))
    for i in 0..<4 {
        let transform = CGAffineTransform(rotationAngle: -.pi * CGFloat(i)/2)
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { point(x,y).applying(transform) }
        mark.addCurve(to:p(30,294),control1:p(-20,330),control2:p(20,330))
        mark.addCurve(to:p(294,30),control1:p(82,113),control2:p(113,82))
    }
    mark.closeSubpath()
    let shape = CGMutablePath()
    shape.addPath(mark)
    let w: CGFloat = n < 64 ? 43 : 36
    for (i,h) in [100,206,137].enumerated() {
        shape.addRoundedRect(in:CGRect(x:CGFloat(i-1)*76-w/2,y:-CGFloat(h)/2,width:w,height:CGFloat(h)),
                             cornerWidth:w/2,cornerHeight:w/2)
    }
    ctx.saveGState()
    ctx.setShadow(offset:CGSize(width:0,height:-10*scale),blur:48*scale,color:color(0xFA6D25,0.48))
    ctx.addPath(shape)
    ctx.setFillColor(color(0xFE7432))
    ctx.fillPath(using:.evenOdd)
    ctx.restoreGState()
    ctx.addPath(shape)
    ctx.clip(using:.evenOdd)
    linear([0xFFF1C8,0xFFBB76,0xFF9148,0xFA592A],point(-138,246),point(126,-264))
    glow(-107,117,216,0xFFFFE4,0.75)
    glow(252,-8,180,0xFFDD87,0.86)
    glow(-36,-289,90,0xFFA248,0.9)
    ctx.addPath(shape)
    ctx.setLineWidth(7)
    ctx.setStrokeColor(color(0xFFF3DE,0.42))
    ctx.strokePath()
    return NSBitmapImageRep(cgImage: ctx.makeImage()!).representation(using:.png,properties:[:])!
}
for size in [16,32,128,256,512] {
    for multiple in [1,2] {
        let suffix = multiple == 2 ? "@2x" : ""
        let image = try render(size * multiple)
        try image.write(to:folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
let command = Process()
command.executableURL = URL(fileURLWithPath:"/usr/bin/iconutil")
command.arguments = ["-c","icns",folder.path,"-o",assets.appendingPathComponent("Mitra.icns").path]
try command.run()
command.waitUntilExit()
exit(command.terminationStatus)
