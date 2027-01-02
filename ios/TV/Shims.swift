import SwiftUI

// The iPhone's screens are compiled with the Apple TV app for the models and the small pieces they
// share with it; they are not shown there. This gives them the one name an Apple TV lacks.

enum TitleDisplayMode {
    case automatic, inline, large
}

extension View {
    func navigationBarTitleDisplayMode(_ mode: TitleDisplayMode) -> some View { self }
}
