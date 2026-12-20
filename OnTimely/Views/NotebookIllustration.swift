import Foundation
import SwiftUI

/// Small, resolution-independent drawings for the margins of the notebook.
enum NotebookIllustration: View {
    case clock, airplane, restingSun, notebook, wallet, finished
    case sky(hour: Int)

    var body: some View {
        Canvas { context, size in
            let width: CGFloat
            switch self {
            case .clock: width = 80
            case .sky: width = 160
            default: width = 120
            }
            let scale = min(size.width / width, size.height / 80)
            context.translateBy(x: (size.width - width * scale) / 2, y: (size.height - 80 * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            let pen = NotebookPen(context: context)
            switch self {
            case .clock: pen.clock()
            case .airplane: pen.airplane()
            case .restingSun: pen.restingSun()
            case .notebook: pen.notebook()
            case .wallet: pen.wallet()
            case .finished: pen.finished()
            case .sky(let hour): pen.sky(hour: hour)
            }
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }
}

private struct NotebookPen {
    let context: GraphicsContext
    private var ink: Color { TaskStyle.text }
    private var paper: Color { TaskStyle.content }
    private var gold: Color { TaskStyle.honey }
    private var clay: Color { TaskStyle.terracotta }

    private func stroke(_ path: Path, _ color: Color, _ width: CGFloat = 2, dash: [CGFloat] = []) {
        context.stroke(path, with: .color(color),
                       style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round, dash: dash))
    }

    private func fill(_ path: Path, _ color: Color) {
        context.fill(path, with: .color(color))
    }

    private func line(_ color: Color, _ width: CGFloat, _ points: CGPoint...) {
        var path = Path()
        path.addLines(points)
        stroke(path, color, width)
    }

    private func circle(_ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
    }

    private func sparkle(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ color: Color) {
        line(color, 2, .init(x: x, y: y - r), .init(x: x, y: y + r))
        line(color, 2, .init(x: x - r * 0.72, y: y), .init(x: x + r * 0.72, y: y))
    }

    func clock() {
        // A flat version of the app icon's dial, sized for the sidebar.
        let dial = circle(40, 40, 30)
        fill(dial, paper)
        stroke(dial, TaskStyle.blue, 5.5)
        let ticks = TaskStyle.blue.opacity(0.75)
        line(ticks, 4, .init(x: 40, y: 18), .init(x: 40, y: 22))
        line(ticks, 4, .init(x: 18, y: 40), .init(x: 22, y: 40))
        line(ticks, 4, .init(x: 58, y: 40), .init(x: 62, y: 40))
        line(TaskStyle.blue, 5.5, .init(x: 29, y: 32), .init(x: 40, y: 40), .init(x: 54, y: 27))
        fill(circle(40, 40, 3.6), TaskStyle.blue)
    }

    func airplane() {
        let trail = Path { p in
            p.move(to: .init(x: 7, y: 53))
            p.addCurve(to: .init(x: 41, y: 59), control1: .init(x: 20, y: 75), control2: .init(x: 45, y: 73))
            p.addCurve(to: .init(x: 56, y: 54), control1: .init(x: 40, y: 44), control2: .init(x: 22, y: 68))
        }
        stroke(trail, TaskStyle.blue, 1.8, dash: [4, 5])
        let plane = Path { p in
            p.addLines([.init(x: 26, y: 30), .init(x: 100, y: 10), .init(x: 75, y: 65),
                        .init(x: 58, y: 48), .init(x: 48, y: 54), .init(x: 45, y: 39)])
            p.closeSubpath()
        }
        fill(plane, TaskStyle.blue.opacity(0.15))
        stroke(plane, TaskStyle.blue, 2.3)
        line(TaskStyle.blue, 2, .init(x: 45, y: 39), .init(x: 99, y: 11), .init(x: 58, y: 48))
        line(TaskStyle.blue, 2, .init(x: 48, y: 54), .init(x: 53, y: 43), .init(x: 58, y: 48))
        sparkle(20, 18, 5, gold)
        sparkle(95, 56, 4, clay)
    }

    func restingSun() {
        for index in 0..<12 {
            let angle = CGFloat(index) * .pi / 6
            let length: CGFloat = index.isMultiple(of: 2) ? 36 : 33
            line(gold, 2.8, .init(x: 57 + 28 * cos(angle), y: 40 + 28 * sin(angle)),
                 .init(x: 57 + length * cos(angle), y: 40 + length * sin(angle)))
        }
        fill(circle(57, 40, 22), gold.opacity(0.35))
        stroke(circle(57, 40, 22), gold, 2.2)
        for x: CGFloat in [48, 65] {
            stroke(Path { p in
                p.move(to: .init(x: x - 4, y: 39))
                p.addQuadCurve(to: .init(x: x + 4, y: 39), control: .init(x: x, y: 44))
            }, ink, 2)
            fill(circle(x + (x < 57 ? -5 : 5), 45, 2.6), clay.opacity(0.6))
        }
        line(TaskStyle.blue, 2, .init(x: 86, y: 16), .init(x: 92, y: 15), .init(x: 87, y: 22), .init(x: 93, y: 21))
        line(TaskStyle.blue, 2, .init(x: 97, y: 5), .init(x: 106, y: 4), .init(x: 98, y: 14), .init(x: 107, y: 13))
    }

    func notebook() {
        let cover = Path(roundedRect: CGRect(x: 30, y: 12, width: 48, height: 58), cornerRadius: 6)
        fill(cover, gold.opacity(0.24))
        stroke(cover, TaskStyle.ochre)
        for y: CGFloat in [23, 34, 45, 56] {
            line(TaskStyle.ochre, 2.8, .init(x: 26, y: y), .init(x: 35, y: y))
        }
        for y: CGFloat in [28, 36, 44] {
            line(TaskStyle.ochre.opacity(0.6), 1.6, .init(x: 44, y: y), .init(x: y == 44 ? 56 : 65, y: y))
        }
        let pencil = Path { p in
            p.addLines([.init(x: 56, y: 60), .init(x: 60, y: 48), .init(x: 94, y: 9),
                        .init(x: 102, y: 16), .init(x: 68, y: 55)])
            p.closeSubpath()
        }
        fill(pencil, paper)
        fill(pencil, clay.opacity(0.35))
        stroke(pencil, TaskStyle.coral)
        line(TaskStyle.coral, 2, .init(x: 60, y: 48), .init(x: 68, y: 55))
        line(TaskStyle.coral, 2, .init(x: 89, y: 15), .init(x: 96, y: 22))
        sparkle(15, 14, 4, gold)
    }

    func wallet() {
        line(TaskStyle.sage, 2, .init(x: 24, y: 31), .init(x: 75, y: 19), .init(x: 79, y: 33))
        fill(circle(72, 21, 14), paper)
        fill(circle(72, 21, 14), gold.opacity(0.4))
        stroke(circle(72, 21, 14), gold)
        stroke(circle(72, 21, 9), gold, 1.4)
        let wallet = Path(roundedRect: CGRect(x: 24, y: 29, width: 67, height: 41), cornerRadius: 7)
        fill(wallet, paper)
        fill(wallet, TaskStyle.sage.opacity(0.2))
        stroke(wallet, TaskStyle.sage, 2.2)
        let clasp = Path(roundedRect: CGRect(x: 70, y: 42, width: 25, height: 15), cornerRadius: 6)
        fill(clasp, paper)
        stroke(clasp, TaskStyle.sage)
        fill(circle(78, 49.5, 2), TaskStyle.sage)
        sparkle(35, 14, 5, gold)
        sparkle(100, 24, 3.5, clay)
    }

    func finished() {
        fill(circle(57, 41, 27), TaskStyle.sage.opacity(0.13))
        stroke(circle(57, 41, 27), TaskStyle.sage, 2.5)
        line(TaskStyle.sage, 4, .init(x: 44, y: 41), .init(x: 54, y: 51), .init(x: 72, y: 31))
        sparkle(20, 22, 6, gold)
        sparkle(91, 13, 5, clay)
        sparkle(100, 48, 7, gold)
        fill(circle(21, 56, 2), clay)
        fill(circle(83, 67, 2), TaskStyle.blue)
    }

    func sky(hour: Int) {
        let night = hour < 6 || hour >= 20
        let lowSun = hour < 10 || hour >= 17
        let x: CGFloat = night ? 100 : (hour < 10 ? 52 : (hour < 17 ? 80 : 108))
        let y: CGFloat = lowSun && !night ? 42 : 27
        if night {
            fill(circle(x, y, 16), gold)
            fill(circle(x + 7, y - 5, 14), paper)
            sparkle(56, 27, 4, TaskStyle.blue)
            sparkle(75, 11, 3, gold)
            sparkle(134, 29, 3.5, gold)
        } else {
            let sun = hour >= 17 ? clay : gold
            fill(circle(x, y, 14), sun.opacity(0.8))
            for i in 0...6 {
                let angle = CGFloat(i) * .pi / 6
                line(sun, 2, .init(x: x + cos(angle) * 19, y: y - sin(angle) * 19),
                     .init(x: x + cos(angle) * 24, y: y - sin(angle) * 24))
            }
            let birdX: CGFloat = hour < 12 ? 108 : 37
            for offset: CGFloat in [0, 14] {
                let start = CGPoint(x: birdX + offset, y: 25 - offset * 0.6)
                stroke(Path { p in
                    p.move(to: start)
                    p.addQuadCurve(to: .init(x: start.x + 6, y: start.y + 4), control: .init(x: start.x + 4, y: start.y))
                    p.addQuadCurve(to: .init(x: start.x + 12, y: start.y), control: .init(x: start.x + 8, y: start.y))
                }, TaskStyle.blue, 1.7)
            }
        }
        let far = Path { p in
            p.move(to: .init(x: 9, y: 59))
            p.addCurve(to: .init(x: 91, y: 47), control1: .init(x: 42, y: 24), control2: .init(x: 48, y: 65))
            p.addQuadCurve(to: .init(x: 153, y: 55), control: .init(x: 126, y: 32))
        }
        fill(far, paper)
        fill(far, TaskStyle.blue.opacity(0.18))
        stroke(far, TaskStyle.blue, 1.7)
        let near = Path { p in
            p.move(to: .init(x: 3, y: 62))
            p.addCurve(to: .init(x: 93, y: 58), control1: .init(x: 23, y: 66), control2: .init(x: 54, y: 30))
            p.addQuadCurve(to: .init(x: 157, y: 59), control: .init(x: 122, y: 70))
        }
        fill(near, paper)
        fill(near, TaskStyle.sage.opacity(0.21))
        stroke(near, TaskStyle.sage, 2)
        line(TaskStyle.sage.opacity(0.7), 1.5, .init(x: 22, y: 69), .init(x: 66, y: 69))
        line(TaskStyle.blue.opacity(0.7), 1.5, .init(x: 76, y: 73), .init(x: 110, y: 73))
    }
}
