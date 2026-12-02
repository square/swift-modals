import TestingSupport
import XCTest
@testable import Logging
@testable import Modals

final class ModalPresentationViewControllerTests: XCTestCase {

    func test_no_leaks_on_teardown() {

        class LifetimeHoldingViewController: UIViewController {
            var lifetime: ModalLifetime?

            func present(vc: UIViewController) {
                lifetime = modalPresenter.present(vc, style: .testFull())
            }
        }

        weak var weakHostContainer: ModalHostContainerViewController?
        weak var weakRoot: UIViewController?
        weak var weakLeaf: UIViewController?

        autoreleasepool {
            let root = LifetimeHoldingViewController()

            var hostContainer: ModalHostContainerViewController? = ModalHostContainerViewController(content: root)

            let leaf = UIViewController()

            root.present(vc: leaf)

            // Capture weak references to validate they are deallocated
            // when the host container goes away.
            weakHostContainer = hostContainer
            weakRoot = root
            weakLeaf = leaf

            XCTAssertNotNil(weakHostContainer)
            XCTAssertNotNil(weakRoot)
            XCTAssertNotNil(weakLeaf)

            // Remove reference to the host. Everything should get torn down.
            hostContainer = nil
        }

        XCTAssertNil(weakHostContainer)
        XCTAssertNil(weakRoot)
        XCTAssertNil(weakLeaf)
    }

    func test_should_log_on_presentation_and_dismissal() throws {
        let handler = TestLogHandler()

        let content = UIViewController()
        let subject = ModalPresentationViewController(content: content)
        subject.logger = Logger(label: ModalsLogging.defaultLoggerLabel, handler)

        let controllers: [UIViewController] = [content, UIViewController(), UIViewController()]
        var presentations: [PresentableModal] = []

        presentations.append(modal(for: controllers[1]))

        // First presentation
        subject.loadViewIfNeeded()
        subject.update(modals: presentations)

        do {
            XCTAssertEqual(handler.logs.count, 1)
            let payload = try XCTUnwrap(handler.logs.last)

            XCTAssert(payload.message.description.contains(/will transition/))

            let event = try XCTUnwrap(ModalPresentationWillTransitionLogEvent(metadata: payload.metadata!))
            XCTAssertEqual(event.presenterViewController, subject)
            XCTAssertEqual(event.fromViewController, controllers[0])
            XCTAssertEqual(event.toViewController, controllers[1])
            XCTAssertEqual(event.transitionState, .entering)
        }

        // Second presentation
        presentations.append(modal(for: controllers[2]))
        subject.update(modals: presentations)

        do {
            XCTAssertEqual(handler.logs.count, 2)
            let payload = try XCTUnwrap(handler.logs.last)

            XCTAssert(payload.message.description.contains(/will transition/))

            let event = try XCTUnwrap(ModalPresentationWillTransitionLogEvent(metadata: payload.metadata!))
            XCTAssertEqual(event.presenterViewController, subject)
            XCTAssertEqual(event.fromViewController, controllers[1])
            XCTAssertEqual(event.toViewController, controllers[2])
            XCTAssertEqual(event.transitionState, .entering)
        }

        // First dismissal
        presentations.removeLast()
        subject.update(modals: presentations)

        do {
            XCTAssertEqual(handler.logs.count, 3)
            let payload = try XCTUnwrap(handler.logs.last)

            XCTAssert(payload.message.description.contains(/will transition/))

            let event = try XCTUnwrap(ModalPresentationWillTransitionLogEvent(metadata: payload.metadata!))
            XCTAssertEqual(event.presenterViewController, subject)
            XCTAssertEqual(event.fromViewController, controllers[2])
            XCTAssertEqual(event.toViewController, controllers[1])
            XCTAssertEqual(event.transitionState, .exiting)
        }

        // Second dismissal
        presentations.removeLast()
        subject.update(modals: presentations)

        do {
            XCTAssertEqual(handler.logs.count, 4)
            let payload = try XCTUnwrap(handler.logs.last)

            XCTAssert(payload.message.description.contains(/will transition/))

            let event = try XCTUnwrap(ModalPresentationWillTransitionLogEvent(metadata: payload.metadata!))
            XCTAssertEqual(event.presenterViewController, subject)
            XCTAssertEqual(event.fromViewController, controllers[1])
            XCTAssertEqual(event.toViewController, controllers[0])
            XCTAssertEqual(event.transitionState, .exiting)
        }
    }

    func test_modal_readded_during_exit_remains_presented() throws {
        let subject = ModalPresentationViewController(content: UIViewController())
        let controller = UIViewController()
        let modal = modal(for: controller)

        try show(vc: subject) { subject in
            subject.update(modals: [modal])
            let presentation = try XCTUnwrap(subject.topmostPresentation)
            let entrance = try XCTUnwrap(presentation.transitionState.animator)
            entrance.stopAnimation(false)
            entrance.finishAnimation(at: .end)

            subject.update(modals: [])
            let exit = try XCTUnwrap(presentation.transitionState.animator)
            exit.pauseAnimation()

            subject.update(modals: [modal])
            XCTAssertEqual(subject.presentedViewControllers, [controller])

            if exit.state == .active {
                exit.stopAnimation(false)
                exit.finishAnimation(at: .end)
            }
            if let entrance = subject.topmostPresentation?.transitionState.animator {
                entrance.stopAnimation(false)
                entrance.finishAnimation(at: .end)
            }

            XCTAssertEqual(subject.presentedViewControllers, [controller])
            XCTAssertTrue(controller.view.isDescendant(of: subject.view))
        }
    }

    func test_update_preserves_interactive_exit_and_completed_dismissal() throws {
        let subject = ModalPresentationViewController(content: UIViewController())
        let modal = modal(for: UIViewController())

        try show(vc: subject) { subject in
            subject.update(modals: [modal])
            let presentation = try XCTUnwrap(subject.topmostPresentation)
            let entrance = try XCTUnwrap(presentation.transitionState.animator)
            entrance.stopAnimation(false)
            entrance.finishAnimation(at: .end)

            var dismissed = false
            subject.transitionOut(presentation: presentation, shouldRemove: false, completion: { dismissed = true })
            let exit = try XCTUnwrap(presentation.transitionState.animator)
            exit.pauseAnimation()

            subject.update(modals: [modal])
            XCTAssertTrue(presentation.transitionState.animator === exit)
            exit.stopAnimation(false)
            exit.finishAnimation(at: .end)
            XCTAssertTrue(dismissed)

            subject.update(modals: [modal])
            XCTAssertTrue(subject.presentedViewControllers.isEmpty)
            XCTAssertNil(modal.viewController.view.window)
        }
    }

    func test_returning_modal_restores_content_from_another_host() throws {
        try assertContentIsRestored(startsExit: true)
    }

    func test_reused_modal_restores_content_from_another_host() throws {
        try assertContentIsRestored(startsExit: false)
    }

    func test_returning_inset_modal_restores_content_below_fill() throws {
        try assertContentIsRestored(
            startsExit: true,
            contentInsets: UIEdgeInsets(top: 10, left: 15, bottom: 20, right: 25)
        )
    }

    func test_reused_inset_modal_restores_content_below_fill() throws {
        try assertContentIsRestored(
            startsExit: false,
            contentInsets: UIEdgeInsets(top: 10, left: 15, bottom: 20, right: 25)
        )
    }

    private func assertContentIsRestored(startsExit: Bool, contentInsets: UIEdgeInsets = .zero) throws {
        let subject = ModalPresentationViewController(content: UIViewController())
        let otherHost = ModalPresentationViewController(content: UIViewController())
        let modal = PresentableModal(
            viewController: UIViewController(),
            presentationStyle: TestFullScreenStyle(
                contentInsets: contentInsets,
                contentInsetsFillColor: contentInsets == .zero ? nil : .blue
            ),
            info: .empty(),
            onDidPresent: nil
        )

        try show(vc: subject) { subject in
            subject.update(modals: [modal])
            let presentation = try XCTUnwrap(subject.topmostPresentation)
            let entrance = try XCTUnwrap(presentation.transitionState.animator)
            entrance.stopAnimation(false)
            entrance.finishAnimation(at: .end)

            if startsExit {
                subject.update(modals: [])
                let exit = try XCTUnwrap(presentation.transitionState.animator)
                exit.pauseAnimation()
            }

            otherHost.view.frame = CGRect(x: 0, y: 0, width: 200, height: 300)
            otherHost.update(modals: [modal])
            let otherPresentation = try XCTUnwrap(otherHost.topmostPresentation)
            XCTAssertTrue(modal.viewController.view.isDescendant(of: otherHost.view))

            subject.update(modals: [modal])
            XCTAssertEqual(subject.presentedViewControllers, [modal.viewController])
            XCTAssertTrue(modal.viewController.parent === presentation.containerViewController)
            XCTAssertTrue(modal.viewController.view.isDescendant(of: subject.view))
            XCTAssertNotNil(modal.viewController.view.window)
            if contentInsets != .zero {
                let fill = try XCTUnwrap(presentation.clippingView.subviews.compactMap { $0 as? InsetFillView }.first)
                XCTAssertEqual(presentation.clippingView.subviews, [modal.viewController.view, fill])
            }

            otherPresentation.clippingView.bounds.size = CGSize(width: 100, height: 150)
            otherPresentation.clippingView.setNeedsLayout()
            otherPresentation.clippingView.layoutIfNeeded()
            XCTAssertEqual(modal.viewController.view.frame, presentation.clippingView.bounds.inset(by: contentInsets))

            otherHost.update(modals: [])
            let otherExit = try XCTUnwrap(otherPresentation.transitionState.animator)
            otherExit.stopAnimation(false)
            otherExit.finishAnimation(at: .end)
            if let entrance = presentation.transitionState.animator {
                entrance.stopAnimation(false)
                entrance.finishAnimation(at: .end)
            }
            XCTAssertTrue(modal.viewController.parent === presentation.containerViewController)
            XCTAssertTrue(modal.viewController.view.isDescendant(of: subject.view))
            XCTAssertNotNil(modal.viewController.view.window)
        }
    }

    // MARK: - Accessibility

    func test_accessibilityViewIsModal_restored_after_nested_dismiss() {
        let content = UIViewController()
        let subject = ModalPresentationViewController(content: content)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.rootViewController = subject
        window.makeKeyAndVisible()

        let modalA = UIViewController()
        let modalB = UIViewController()

        // Present modal A
        subject.update(modals: [modal(for: modalA)])

        // Find modal A's ContainerView
        let containerViews = subject.view.subviews.filter {
            String(describing: type(of: $0)).contains("ContainerView")
        }
        XCTAssertEqual(containerViews.count, 1, "Expected one ContainerView after presenting modal A")
        let containerA = containerViews[0]
        XCTAssertTrue(
            containerA.accessibilityViewIsModal,
            "Modal A's ContainerView should have accessibilityViewIsModal = true"
        )

        // Present modal B on top of A
        subject.update(modals: [modal(for: modalA), modal(for: modalB)])

        // Now modal B's container should be modal, A's should not
        let containerViewsAfterB = subject.view.subviews.filter {
            String(describing: type(of: $0)).contains("ContainerView")
        }
        XCTAssertEqual(containerViewsAfterB.count, 2, "Expected two ContainerViews after presenting modal B")

        // Dismiss modal B — only A remains
        subject.update(modals: [modal(for: modalA)])

        // Wait for the exit animation to complete
        let expectation = expectation(description: "animation")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2.0)

        // Modal A's ContainerView should have accessibilityViewIsModal restored to true
        let containerViewsAfterDismiss = subject.view.subviews.filter {
            String(describing: type(of: $0)).contains("ContainerView")
        }
        XCTAssertEqual(containerViewsAfterDismiss.count, 1, "Expected one ContainerView after dismissing modal B")
        XCTAssertTrue(
            containerViewsAfterDismiss[0].accessibilityViewIsModal,
            "BUG: Modal A's ContainerView has accessibilityViewIsModal = false after nested dismiss. Parent screen elements will leak through."
        )

        window.resignKey()
        window.isHidden = true
    }

    func modal(for vc: UIViewController) -> PresentableModal {
        PresentableModal(
            viewController: vc,
            presentationStyle: TestFullScreenStyle(),
            info: .empty(),
            onDidPresent: nil
        )
    }
}
