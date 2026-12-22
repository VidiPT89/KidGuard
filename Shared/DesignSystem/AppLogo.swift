import SwiftUI

/// The app's icon, shown inside the app with the same rounded corners the system gives it.
struct AppLogo: View {
    var body: some View {
        GeometryReader { proxy in
            Image("Logo")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: proxy.size.width * 0.2237, style: .continuous))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
