import SwiftUI
import UIKit

final class ScreenStore {}

struct DuplicateView: View {
    var body: some View { Text("First duplicate") }
}

struct DuplicateView: View {
    @State private var store = ScreenStore()

    var body: some View {
        let transientID = UUID()
        return NavigationStack {
            VStack {
                ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                    Text("Hardcoded row")
                        .id(transientID)
                        .onTapGesture { open(row) }
                }
                Button { openCamera() } label: {
                    Image(systemName: "camera")
                }
            }
            .background(.ultraThinMaterial)
            .blur(radius: 2)
            .shadow(radius: 8)
            .drawingGroup()
            .animation(.default)
            .animation(.linear.repeatForever(autoreverses: true), value: store)
            .overlay {
                PhaseAnimator([false, true]) { _ in Color.clear }
            }
        }
    }

    func run() {
        Task.detached { await refresh() }
        Task { await refresh() }
        let bytes = try! Data(contentsOf: URL(string: "https://example.invalid")!)
        let value = bytes as! NSData
        _ = value
    }

    func layout(_ child: UIView, in parent: UIView) {
        child.rightAnchor.constraint(equalTo: parent.rightAnchor).isActive = true
        let selector = NSSelectorFromString("legacyTap:")
        _ = selector
        let host = UIHostingController(rootView: self)
        host.navigationController?.pushViewController(UIViewController(), animated: true)
    }
}
