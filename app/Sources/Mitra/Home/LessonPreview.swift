import SwiftUI

/// Small, self-contained illustrations of the three lessons on the launcher.
enum LessonPreview: CaseIterable {
  case molecule, cycle, moon

  var title: String {
    switch self {
    case .molecule: "Water in 3D"
    case .cycle: "Water cycle"
    case .moon: "Moon in Hindi"
    }
  }

  var detail: String {
    switch self {
    case .molecule: "Rotate model"
    case .cycle: "Take quiz"
    case .moon: "Watch orbit"
    }
  }

  var prompt: String {
    switch self {
    case .molecule: "Draw a 3D water molecule"
    case .cycle: "Show the water cycle"
    case .moon: "Show the Moon orbiting Earth in 3D in Hindi"
    }
  }

  var illustration: some View {
    Canvas { ctx, size in
      ctx.scaleBy(x: size.width / 54, y: size.height / 44)
      func disk(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        ctx.fill(Path(ellipseIn: CGRect(x:x-r, y:y-r, width:r*2, height:r*2)), with:.color(color))
      }
      func line(_ a: CGPoint, _ b: CGPoint, _ width: CGFloat, _ color: Color) {
        var p=Path()
        p.move(to:a)
        p.addLine(to:b)
        ctx.stroke(p, with:.color(color), style:StrokeStyle(lineWidth:width, lineCap:.round))
      }
      func hill(_ path: [CGPoint], _ color: Color) {
        var p=Path()
        p.addLines(path)
        p.closeSubpath()
        ctx.fill(p, with:.color(color))
      }
      let rect = Path(CGRect(x:0,y:0,width:54,height:44))
      switch self {
      case .molecule:
        ctx.fill(rect, with:.color(Color(red:0.17,green:0.22,blue:0.36)))
        for point in [CGPoint(x:10,y:27), CGPoint(x:42,y:32)] {
          line(CGPoint(x:28,y:16),point,4,Color(white:0.72))
          disk(point.x,point.y,6.6,Color(red:0.75,green:0.83,blue:1))
          disk(point.x-1,point.y-1.4,4.7,.white)
        }
        disk(28,16,11,Color(red:0.77,green:0.26,blue:0.31))
        disk(27,14,9,Color(red:1,green:0.48,blue:0.43))
        disk(24,11,2,.white.opacity(0.55))
      case .cycle:
        ctx.fill(rect, with:.color(Color(red:0.36,green:0.69,blue:0.87)))
        disk(12,12,6,Color(red:1,green:0.87,blue:0.52))
        hill([.init(x:0,y:36),.init(x:34,y:15),.init(x:56,y:30),.init(x:56,y:48),.init(x:0,y:48)],Color(red:0.13,green:0.37,blue:0.46))
        hill([.init(x:0,y:20),.init(x:33,y:34),.init(x:55,y:25),.init(x:55,y:45),.init(x:0,y:45)],Color(red:0.17,green:0.51,blue:0.46))
        hill([.init(x:0,y:32),.init(x:49,y:32),.init(x:19,y:36),.init(x:58,y:45),.init(x:0,y:45)],MitraMark.teal)
        for i in [30,36,42] {
          disk(CGFloat(i),i==36 ? 10:13,i==36 ? 6:4,.white)
          line(.init(x:CGFloat(i),y:20),.init(x:CGFloat(i)-2,y:24),1.6,.white)
        }
      case .moon:
        ctx.fill(rect, with:.color(Color(red:0.19,green:0.19,blue:0.37)))
        disk(25,22,11,Color(red:0.64,green:0.69,blue:1))
        disk(28,23,9,Color(red:0.48,green:0.54,blue:0.91))
        disk(27,18,2,.white.opacity(0.26))
        disk(20,23,3,.white.opacity(0.26))
        var tilted=ctx
        tilted.translateBy(x:27,y:22)
        tilted.rotate(by:.degrees(-24))
        tilted.stroke(Path(ellipseIn:.init(x:-24,y:-8,width:48,height:16)),with:.color(.white.opacity(0.68)),lineWidth:1)
        disk(45,9,4,Color(white:0.97))
        disk(10,11,1,.white)
        disk(40,33,1,.white)
      }
    }
    .frame(width:54,height:44)
    .clipShape(RoundedRectangle(cornerRadius:9,style:.continuous))
    .accessibilityHidden(true)
  }
}
