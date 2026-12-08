#if DEBUG && targetEnvironment(simulator)
import SwiftData
import UIKit

/// Simulator-only helper that fills the timeline with a few months of fake
/// photos, so the Weeks / Months / Years views can be tested. Never compiled
/// into builds for a real iPhone.
enum SampleData {
    static func insert(into context: ModelContext, days: Int = 150) async {
        let calendar = Calendar.current
        let palette: [UIColor] = [
            UIColor(red: 0.72, green: 0.78, blue: 0.64, alpha: 1),
            UIColor(red: 0.95, green: 0.85, blue: 0.78, alpha: 1),
            UIColor(red: 0.84, green: 0.88, blue: 0.78, alpha: 1),
            UIColor(red: 0.98, green: 0.93, blue: 0.80, alpha: 1),
        ]
        let captions = ["First smile!", "Bath time", "Sleepy morning", "Tummy time", "Visiting grandma", "", "", ""]

        for offset in 1...days {
            // Skip about one day in five so the calendars show some gaps.
            guard Int.random(in: 0..<5) != 0,
                  let day = calendar.date(byAdding: .day, value: -offset, to: .now),
                  let date = calendar.date(bySettingHour: Int.random(in: 8...19), minute: Int.random(in: 0...59),
                                           second: 0, of: day) else { continue }
            let color = palette[offset % palette.count]
            let image = UIGraphicsImageRenderer(size: CGSize(width: 900, height: 1200)).image { ctx in
                color.setFill()
                ctx.fill(CGRect(x: 0, y: 0, width: 900, height: 1200))
                let text = date.formatted(.dateTime.month(.abbreviated).day()) as NSString
                text.draw(at: CGPoint(x: 80, y: 520), withAttributes: [
                    .font: UIFont.systemFont(ofSize: 140, weight: .bold),
                    .foregroundColor: UIColor(red: 0.32, green: 0.44, blue: 0.25, alpha: 1),
                ])
            }
            let place = ["Boston, MA", "Cambridge, MA", "Brookline, MA"][offset % 3]
            guard let output = await ImageProcessor.process(image, stamp: PhotoStamp(date: date, place: place))
            else { continue }
            context.insert(Memory(createdAt: date, caption: captions.randomElement() ?? "", placeName: place,
                                  imageData: output.fullData, thumbnailData: output.thumbnailData))
        }
        try? context.save()
    }
}
#endif
