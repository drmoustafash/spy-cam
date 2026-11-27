import SwiftUI
import AVFoundation
import AVKit

final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
    var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
}

/// Live camera preview with tap-to-focus, pinch-to-zoom and (iOS 17.2+)
/// start/stop with the hardware volume buttons.
struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession
    var volumeButtonsEnabled: Bool
    var onFocus: (_ devicePoint: CGPoint, _ viewPoint: CGPoint) -> Void
    var onPinch: (_ state: UIGestureRecognizer.State, _ scale: CGFloat) -> Void
    var onHardwareButton: () -> Void

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView()
        view.backgroundColor = .black
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        let pinch = UIPinchGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.pinched(_:)))
        view.addGestureRecognizer(tap)
        view.addGestureRecognizer(pinch)
        context.coordinator.updateHardwareButtons(on: view, enabled: volumeButtonsEnabled)
        return view
    }

    func updateUIView(_ view: PreviewUIView, context: Context) {
        context.coordinator.parent = self
        context.coordinator.updateHardwareButtons(on: view, enabled: volumeButtonsEnabled)
    }

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    final class Coordinator: NSObject {
        var parent: CameraPreview
        private var buttonInteraction: UIInteraction?

        init(parent: CameraPreview) {
            self.parent = parent
        }

        @objc func tapped(_ gesture: UITapGestureRecognizer) {
            guard let view = gesture.view as? PreviewUIView else { return }
            let point = gesture.location(in: view)
            parent.onFocus(view.previewLayer.captureDevicePointConverted(fromLayerPoint: point), point)
        }

        @objc func pinched(_ gesture: UIPinchGestureRecognizer) {
            parent.onPinch(gesture.state, gesture.scale)
        }

        func updateHardwareButtons(on view: UIView, enabled: Bool) {
            guard #available(iOS 17.2, *) else { return }
            if enabled, buttonInteraction == nil {
                let interaction = AVCaptureEventInteraction { [weak self] event in
                    if event.phase == .ended { self?.parent.onHardwareButton() }
                }
                view.addInteraction(interaction)
                buttonInteraction = interaction
            } else if !enabled, let interaction = buttonInteraction {
                view.removeInteraction(interaction)
                buttonInteraction = nil
            }
        }
    }
}
