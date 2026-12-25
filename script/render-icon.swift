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
    linear([0x2B3347,0x151923],point(512,924),point(512,100))
    ctx.addPath(tile)
    ctx.setStrokeColor(color(0xFFFFFF,0.15))
    ctx.setLineWidth(7)
    ctx.strokePath()
    let barWidth: CGFloat = n <= 32 ? 93 : 84
    for i in 0..<5 {
        let h: CGFloat = [204,460,276,460,204][i]
        let rect = CGRect(x:512+CGFloat(i-2)*124-barWidth/2,y:512-h/2,width:barWidth,height:h)
        ctx.addPath(CGPath(roundedRect:rect,cornerWidth:barWidth/2,cornerHeight:barWidth/2,transform:nil))
        ctx.setFillColor(color([0x8195FF,0x8195FF,0xA6BDFF,0x61D4D9,0x61D4D9][i]))
        ctx.fillPath()
    }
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
