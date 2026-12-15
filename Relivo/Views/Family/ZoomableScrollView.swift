import SwiftUI
import UIKit

/// Системний UIScrollView з масштабуванням щипком: плавно, з пружинним відскоком,
/// без обрізання вмісту. SwiftUI-вміст живе всередині через UIHostingController.
struct ZoomableScrollView<Content: View>: UIViewRepresentable {
    let contentSize: CGSize
    /// Точка вмісту, яку тримати по центру екрана; зміна `focusToken` плавно прокручує до неї.
    let focusPoint: CGPoint
    let focusToken: AnyHashable
    /// Зміна значення повертає масштаб 100 %.
    let resetToken: Int
    @ViewBuilder let content: () -> Content

    static var minZoom: CGFloat { 0.35 }
    static var maxZoom: CGFloat { 2.5 }

    func makeCoordinator() -> Coordinator {
        Coordinator(hosting: UIHostingController(rootView: content()))
    }

    func makeUIView(context: Context) -> UIScrollView {
        let scroll = CenteringScrollView()
        scroll.delegate = context.coordinator
        scroll.minimumZoomScale = Self.minZoom
        scroll.maximumZoomScale = Self.maxZoom
        scroll.bouncesZoom = true
        scroll.alwaysBounceVertical = true
        scroll.alwaysBounceHorizontal = true
        scroll.showsVerticalScrollIndicator = false
        scroll.showsHorizontalScrollIndicator = false
        scroll.backgroundColor = .clear
        scroll.contentInsetAdjustmentBehavior = .never
        scroll.decelerationRate = .normal

        let hosting = context.coordinator.hosting
        hosting.safeAreaRegions = []
        hosting.sizingOptions = []
        hosting.view.backgroundColor = .clear
        hosting.view.frame = CGRect(origin: .zero, size: contentSize)
        scroll.addSubview(hosting.view)
        scroll.contentSize = contentSize

        let doubleTap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        doubleTap.cancelsTouchesInView = false
        doubleTap.delaysTouchesEnded = false
        scroll.addGestureRecognizer(doubleTap)

        context.coordinator.scrollView = scroll
        context.coordinator.contentSize = contentSize
        context.coordinator.focusToken = focusToken
        context.coordinator.resetToken = resetToken
        context.coordinator.pendingFocus = focusPoint
        return scroll
    }

    func updateUIView(_ scroll: UIScrollView, context: Context) {
        let coordinator = context.coordinator
        coordinator.hosting.rootView = content()

        if coordinator.contentSize != contentSize {
            coordinator.contentSize = contentSize
            let zoom = scroll.zoomScale
            let view = coordinator.hosting.view!
            view.bounds = CGRect(origin: .zero, size: contentSize)
            view.center = CGPoint(x: contentSize.width * zoom / 2, y: contentSize.height * zoom / 2)
            scroll.contentSize = CGSize(width: contentSize.width * zoom, height: contentSize.height * zoom)
            (scroll as? CenteringScrollView)?.centerContent()
        }

        if coordinator.resetToken != resetToken {
            coordinator.resetToken = resetToken
            UIView.animate(withDuration: 0.45, delay: 0, usingSpringWithDamping: 0.85, initialSpringVelocity: 0) {
                scroll.zoomScale = 1
                coordinator.scroll(to: focusPoint, animated: false)
            }
        }

        if coordinator.focusToken != focusToken {
            coordinator.focusToken = focusToken
            coordinator.scroll(to: focusPoint, animated: true)
        }

        if coordinator.pendingFocus != nil {
            coordinator.pendingFocus = focusPoint
        }
    }

    @MainActor
    final class Coordinator: NSObject, UIScrollViewDelegate {
        let hosting: UIHostingController<Content>
        weak var scrollView: UIScrollView?
        var contentSize: CGSize = .zero
        var focusToken: AnyHashable = 0
        var resetToken = 0
        /// Прокрутка до центру після першого розміщення.
        var pendingFocus: CGPoint?

        init(hosting: UIHostingController<Content>) {
            self.hosting = hosting
        }

        func viewForZooming(in scrollView: UIScrollView) -> UIView? {
            hosting.view
        }

        func scrollViewDidZoom(_ scrollView: UIScrollView) {
            (scrollView as? CenteringScrollView)?.centerContent()
        }

        func scroll(to point: CGPoint, animated: Bool) {
            guard let view = scrollView, view.bounds.width > 0 else { return }
            moveContent(of: view, to: point, animated: animated)
        }

        private func moveContent(of scroll: UIScrollView, to point: CGPoint, animated: Bool) {
            let zoom = scroll.zoomScale
            let inset = scroll.contentInset
            var offset = CGPoint(
                x: point.x * zoom - scroll.bounds.width / 2,
                y: point.y * zoom - scroll.bounds.height / 2
            )
            let maxX = max(-inset.left, scroll.contentSize.width - scroll.bounds.width + inset.right)
            let maxY = max(-inset.top, scroll.contentSize.height - scroll.bounds.height + inset.bottom)
            offset.x = min(max(offset.x, -inset.left), maxX)
            offset.y = min(max(offset.y, -inset.top), maxY)
            if animated {
                UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 0.88, initialSpringVelocity: 0) {
                    scroll.contentOffset = offset
                }
            } else {
                scroll.contentOffset = offset
            }
        }

        func didLayout(_ view: UIScrollView) {
            guard let point = pendingFocus, view.bounds.width > 0 else { return }
            pendingFocus = nil
            scroll(to: point, animated: false)
        }

        @objc func handleDoubleTap(_ gesture: UITapGestureRecognizer) {
            guard let scroll = scrollView else { return }
            if scroll.zoomScale < 1.4 {
                let location = gesture.location(in: hosting.view)
                let target: CGFloat = 1.8
                let size = CGSize(width: scroll.bounds.width / target, height: scroll.bounds.height / target)
                let rect = CGRect(x: location.x - size.width / 2, y: location.y - size.height / 2, width: size.width, height: size.height)
                scroll.zoom(to: rect, animated: true)
            } else {
                scroll.setZoomScale(1, animated: true)
            }
        }
    }
}

/// Тримає вміст по центру, коли він менший за екран.
final class CenteringScrollView: UIScrollView {
    override func layoutSubviews() {
        super.layoutSubviews()
        centerContent()
        if let coordinator = delegate as? AnyCoordinatorLayout {
            coordinator.didLayout(self)
        }
    }

    func centerContent() {
        let horizontal = max(0, (bounds.width - contentSize.width) / 2)
        let vertical = max(0, (bounds.height - contentSize.height) / 2)
        let insets = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
        if contentInset != insets { contentInset = insets }
    }
}

@MainActor
protocol AnyCoordinatorLayout: AnyObject {
    func didLayout(_ scroll: UIScrollView)
}

extension ZoomableScrollView.Coordinator: AnyCoordinatorLayout {}
