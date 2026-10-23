import Foundation

enum ModuleGrid {
    static let spacing: Double = 20
    private static let maximumCoordinate: Double = 100_000
    private static let maximumSize: Double = 10_000

    static func normalized(_ frame: ModuleFrame) -> ModuleFrame {
        ModuleFrame(
            x: snap(frame.x, fallback: 0, minimum: 0, maximum: maximumCoordinate),
            y: snap(frame.y, fallback: 0, minimum: 0, maximum: maximumCoordinate),
            width: snap(frame.width, fallback: 320, minimum: 200, maximum: maximumSize),
            height: snap(frame.height, fallback: 240, minimum: 160, maximum: maximumSize)
        )
    }

    static func defaultFrame(for kind: SectionModuleKind) -> ModuleFrame {
        kind == .calendar ? ModuleFrame(width: 440, height: 380) : ModuleFrame()
    }

    /// Find a clear grid position, including gaps left by manually moved cards.
    static func nextFrame(for kind: SectionModuleKind, among modules: [SectionModule]) -> ModuleFrame {
        let size = defaultFrame(for: kind)
        let existing = modules.map { normalized($0.frame) }
        let rows = Set([spacing] + existing.map { $0.y + $0.height + spacing }).sorted()
        let columns = Set([spacing] + existing.map { $0.x + $0.width + spacing }).sorted()
        for y in rows where y <= maximumCoordinate {
            for x in columns where x <= maximumCoordinate && x + size.width <= 1_200 {
                let candidate = ModuleFrame(x: x, y: y, width: size.width, height: size.height)
                let overlaps = existing.contains {
                    candidate.x < $0.x + $0.width + spacing && candidate.x + candidate.width + spacing > $0.x
                        && candidate.y < $0.y + $0.height + spacing && candidate.y + candidate.height + spacing > $0.y
                }
                if !overlaps { return normalized(candidate) }
            }
        }
        // The normal canvas is unbounded vertically; extreme imported layouts can use a new column.
        let right = existing.map { $0.x + $0.width + spacing }.max() ?? spacing
        return normalized(ModuleFrame(x: right, y: spacing, width: size.width, height: size.height))
    }

    private static func snap(_ value: Double, fallback: Double, minimum: Double, maximum: Double) -> Double {
        let finite = value.isFinite ? value : fallback
        let clamped = min(maximum, max(minimum, finite))
        return (clamped / spacing).rounded() * spacing
    }
}
