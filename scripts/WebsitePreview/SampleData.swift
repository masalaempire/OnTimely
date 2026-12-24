import Foundation
import SwiftData

@MainActor
enum SampleData {
    static func populate(_ context: ModelContext, sections: CustomSectionStore) throws {
        let calendar = Calendar.current
        let now = Date.now
        let today = calendar.startOfDay(for: now)
        func date(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
            let base = calendar.date(byAdding: .day, value: day, to: today)!
            return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: base)!
        }

        for (index, title) in [
            "Ask Jules for the final cover art",
            "Pick up film from the lab",
            "Reserve a table for Sunday brunch",
            "Look up trains to the coast",
            "Send the book club my reading picks",
            "Replace the loose strap on my camera",
            "Try the lemon cake recipe from Mae",
            "Renew my library card"
        ].enumerated() {
            context.insert(TaskItem(title: title, createdAt: date(-1, 10 + index)))
        }

        func plan(_ title: String, at start: Date, hours: Int = 2, finished: Bool = false, working: Bool = false) {
            let task = TaskItem(title: title, createdAt: start.addingTimeInterval(-86400))
            task.activatedAt = task.createdAt
            task.status = finished ? .completed : .active
            task.suggestedStartDate = start
            task.dueDate = start.addingTimeInterval(Double(hours) * 3600)
            task.hasConfirmedWorking = working
            if finished { task.completedAt = start.addingTimeInterval(45 * 60) }
            context.insert(task)
        }

        for (day, title) in [(-22, "Book studio"), (-20, "Film order"), (-17, "Scout pier"),
                             (-15, "Test prints"), (-12, "Photo walk"), (-10, "Scan film"),
                             (-7, "Edit portraits"), (-5, "Cover ideas"), (-3, "Paper samples"),
                             (-2, "Page layout"), (-1, "Proof captions")] {
            plan(title, at: date(day, 9 + abs(day) % 9, abs(day * 17) % 60), finished: true)
        }
        plan("Return library books", at: date(0, 8), finished: true)
        plan("Send the printer our page count", at: date(0, 9, 30), finished: true)
        plan("Choose photos for the winter zine", at: date(0, 12, 30), hours: 3, working: true)
        plan("Review the cover with Jules", at: date(0, 16))
        plan("Pack the camera bag", at: date(0, 18, 30))
        plan("Harbor shoot", at: date(1, 7))
        plan("Back up scans", at: date(1, 14))
        plan("Print proofs", at: date(3, 10))
        plan("Mail copies", at: date(5, 11))
        plan("Gallery visit", at: date(6, 15))

        let notes = [
            ("Winter zine", """
                A small collection of photographs from the harbor, just before the city wakes up.

                ## Opening spread
                Start with the blue hour. Leave the left page blank except for the date and tide.

                ## Shortlist
                - The first ferry crossing the bay
                - A red scarf on the last bench
                - Steam rising from the coffee cart

                ## Print notes
                **24 pages** on warm white stock. Ask Jules for a second cover in deep blue.
                """),
            ("Harbor walk", "Meet by the old ticket booth. Follow the boardwalk to the lighthouse."),
            ("Reading list", "The Summer Book, A Field Guide to Getting Lost, and The Living Mountain."),
            ("Sunday brunch", "Lemon cake, baked eggs, fresh bread and a big pot of coffee."),
            ("Darkroom", "Try a softer contrast filter for the negatives from the pier.")
        ]
        for (index, note) in notes.enumerated() {
            context.insert(NoteItem(title: note.0, markdown: note.1, now: date(-index, 9)))
        }

        let bills: [(String, Decimal, SubscriptionCategory, Int)] = [
            ("Film club", 12, .entertainment, 1), ("Studio storage", 4.99, .cloud, 3),
            ("Photo editor", 9.99, .software, 7), ("Climbing gym", 26, .membership, 14)
        ]
        for (name, amount, category, offset) in bills {
            let day = SubscriptionSchedule.billingDay(containing: date(offset, 12))
            let first = SubscriptionSchedule.calendar.date(byAdding: .month, value: -2, to: day)!
            let schedule = SubscriptionSchedule(firstDueDay: first, count: 1, unit: .month)
            context.insert(TrackedSubscription(name: name, amount: amount, currencyCode: "USD",
                                               category: category, schedule: schedule, leadDays: 2))
        }
        try context.save()

        let studio = try sections.createSection(name: "Photo journal", icon: "camera", colorName: "plum")
        try sections.createSection(name: "Weekend trips", icon: "mountain.2", colorName: "sage")
        func add(_ kind: SectionModuleKind, _ title: String, _ frame: ModuleFrame, _ text: String = "") throws {
            var module = try sections.addModule(sectionID: studio.id, kind: kind)
            module.title = title
            module.frame = frame
            module.text = text
            try sections.updateModule(sectionID: studio.id, module: module)
        }
        try add(.calendar, "Shoot schedule", .init(x: 20, y: 20, width: 480, height: 620))
        try add(.text, "Before sunrise", .init(x: 520, y: 20, width: 340, height: 300), """
            Meet Jules at the ferry terminal at 7.

            • Wide shot of the empty pier
            • Reflections in the ticket window
            • First boat out of the harbor

            The light changes fast. Take the wide shot first, then head down to the water.
            """)
        try add(.text, "In the bag", .init(x: 520, y: 340, width: 340, height: 300), """
            35 mm camera and two rolls of film
            Tripod and cable release
            Light meter and spare battery

            Blank labels for the film canisters
            A cloth for the lens

            Don’t forget the thermos!
            """)
    }
}
