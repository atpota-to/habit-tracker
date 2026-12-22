// The system's camera, for one photo (docs/ios/port/11-screens-home-checkin.md
// §8.3). SwiftUI has none of its own. Present it full screen, only where
// `DeviceTraits.hasCamera`.

import SwiftUI
import UIKit

struct CameraPicker: UIViewControllerRepresentable {
    /// The photo as taken, or nil when it was let go. The caller takes the
    /// camera down.
    let onDone: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let camera = UIImagePickerController()
        camera.sourceType = .camera
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ camera: UIImagePickerController, context: Context) {
        context.coordinator.onDone = onDone
    }

    func makeCoordinator() -> Coordinator { Coordinator(onDone: onDone) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        var onDone: (Data?) -> Void

        init(onDone: @escaping (Data?) -> Void) { self.onDone = onDone }

        func imagePickerController(
            _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            // Its orientation goes with it: `ImagePrep` turns it upright.
            onDone((info[.originalImage] as? UIImage)?.jpegData(compressionQuality: 0.95))
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onDone(nil) }
    }
}
