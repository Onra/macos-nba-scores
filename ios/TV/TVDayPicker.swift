import SwiftUI

/// Stands where the iPhone's calendar is, which an Apple TV has not: the iPhone's screens are not shown there.
struct TVDayPicker: View {
    let days: [String]
    let selected: String
    let current: String
    var latest = "Today"
    let pick: (String) -> Void

    var body: some View { EmptyView() }
}
