import Foundation
import SwiftData

/// One captured photo plus its caption.
///
/// Every property has a default value and nothing is marked `.unique`.
/// Those are the two rules CloudKit sync needs, so turning on iCloud in v2
/// won't require changing this model.
@Model
final class Memory {
    /// When the photo was taken. The timeline groups memories by this date.
    var createdAt: Date = Date.now

    /// Optional short caption. An empty string means "no caption".
    var caption: String = ""

    /// City where the photo was taken, e.g. "Boston, MA". Empty if unknown
    /// or location access is off. Exact coordinates are never stored.
    var placeName: String = ""

    /// The full-size JPEG (max 2048 px). `.externalStorage` lets SwiftData keep
    /// large blobs as separate files instead of inside the database.
    @Attribute(.externalStorage) var imageData: Data?

    /// A small JPEG (max 400 px) so the timeline scrolls smoothly.
    var thumbnailData: Data?

    init(createdAt: Date = .now, caption: String = "", placeName: String = "",
         imageData: Data?, thumbnailData: Data?) {
        self.createdAt = createdAt
        self.caption = caption
        self.placeName = placeName
        self.imageData = imageData
        self.thumbnailData = thumbnailData
    }
}
