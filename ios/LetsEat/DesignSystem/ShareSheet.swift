import SwiftUI
import UIKit

struct SharePayload: Identifiable {
    let id = UUID()
    let items: [Any]
}

/// Presents the system share sheet from an invisible host so it isn’t wrapped in a second sheet.
struct SharePresenter: UIViewControllerRepresentable {
    @Binding var payload: SharePayload?

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> UIViewController {
        let controller = UIViewController()
        controller.view.backgroundColor = .clear
        controller.view.isUserInteractionEnabled = false
        return controller
    }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard let payload, context.coordinator.presentedID != payload.id else { return }
        guard controller.presentedViewController == nil else { return }
        context.coordinator.presentedID = payload.id
        let binding = $payload
        let payloadID = payload.id
        let activity = UIActivityViewController(activityItems: payload.items, applicationActivities: nil)
        activity.completionWithItemsHandler = { _, _, _, _ in
            DispatchQueue.main.async {
                if binding.wrappedValue?.id == payloadID {
                    binding.wrappedValue = nil
                }
            }
        }
        if let popover = activity.popoverPresentationController {
            popover.sourceView = controller.view
            popover.sourceRect = CGRect(x: controller.view.bounds.midX, y: controller.view.bounds.midY, width: 1, height: 1)
            popover.permittedArrowDirections = []
        }
        controller.present(activity, animated: true)
    }

    final class Coordinator {
        var presentedID: UUID?
    }
}
