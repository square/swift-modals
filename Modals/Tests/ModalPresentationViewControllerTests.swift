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

    /// An update must preserve an interactive exit and allow its dismissal callback to finish.
    func test_update_preserves_interactive_exit() throws {
        let subject = ModalPresentationViewController(content: UIViewController())
        let modal = modal(for: UIViewController())

        try show(vc: subject) { subject in
            // Finish entrance so this test isolates dismissal behavior.
            subject.update(modals: [modal])
            let presentation = try XCTUnwrap(subject.topmostPresentation)
            let entrance = try XCTUnwrap(presentation.transitionState.animator)
            entrance.stopAnimation(false)
            entrance.finishAnimation(at: .end)

            // The dismissal callback has not yet removed the modal from the requested list.
            var dismissed = false
            subject.transitionOut(presentation: presentation, shouldRemove: false, completion: { dismissed = true })
            let exit = try XCTUnwrap(presentation.transitionState.animator)
            exit.pauseAnimation()

            // Repeating the requested list must leave the same exit animator running.
            subject.update(modals: [modal])
            XCTAssertTrue(presentation.transitionState.animator === exit)
            exit.stopAnimation(false)
            exit.finishAnimation(at: .end)
            XCTAssertTrue(dismissed)
        }
    }

    /// A modal that returns during its exit must reclaim content that moved to another host.
    func test_returning_modal_restores_content_from_another_host() throws {
        // Retain the original presentation by pausing its removal exit.
        try assertContentIsRestored(startsExit: true)
    }

    /// A retained presentation must reclaim its content even when no exit has started.
    func test_reused_modal_restores_content_from_another_host() throws {
        // Leave the original presentation active while another host takes the content.
        try assertContentIsRestored(startsExit: false)
    }

    /// Transfers one modal between two hosts and checks that the former owner's exit cannot undo its return.
    private func assertContentIsRestored(startsExit: Bool) throws {
        let subject = ModalPresentationViewController(content: UIViewController())
        let otherHost = ModalPresentationViewController(content: UIViewController())
        let handler = TestLogHandler()
        subject.logger = Logger(label: ModalsLogging.defaultLoggerLabel, handler)
        let modal = PresentableModal(
            viewController: UIViewController(),
            presentationStyle: TestFullScreenStyle(
                // Insets and a fill make both layout and subview order part of the ownership check.
                contentInsets: UIEdgeInsets(top: 10, left: 15, bottom: 20, right: 25),
                contentInsetsFillColor: .blue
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
                // Keep the original container alive until the modal is requested again.
                subject.update(modals: [])
                let exit = try XCTUnwrap(presentation.transitionState.animator)
                exit.pauseAnimation()
            }

            // The second host takes the same content controller from the retained presentation.
            otherHost.view.frame = CGRect(x: 0, y: 0, width: 200, height: 300)
            otherHost.update(modals: [modal])
            let otherPresentation = try XCTUnwrap(otherHost.topmostPresentation)
            XCTAssertTrue(modal.viewController.view.isDescendant(of: otherHost.view))

            // Reuse the original presentation and restore its content below the inset fill.
            subject.update(modals: [modal])
            XCTAssertEqual(
                handler.logs.filter { $0.message.description == "Restoring modal content from another presenter" }
                    .map(\.metadata),
                [[
                    "modalViewController": "\(modal.viewController)",
                    "previousPresenterViewController": "\(otherHost)",
                    "presenterViewController": "\(subject)",
                ]]
            )
            XCTAssertEqual(subject.presentedViewControllers, [modal.viewController])
            let fill = try XCTUnwrap(presentation.clippingView.subviews.last as? InsetFillView)
            XCTAssertEqual(presentation.clippingView.subviews, [modal.viewController.view, fill])

            // Complete the losing host's exit to ensure it cannot detach the returned content.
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

    // MARK: - Style updates

    func test_presented_modal_lays_out_again_when_update_changes_its_style() {
        let content = UIViewController()
        let subject = ModalPresentationViewController(content: content)

        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.rootViewController = subject
        window.makeKeyAndVisible()
        defer {
            window.resignKey()
            window.isHidden = true
        }

        let modalViewController = UIViewController()
        let presented = expectation(description: "presented")

        subject.update(modals: [
            PresentableModal(
                viewController: modalViewController,
                presentationStyle: VerticalInsetStyle(inset: 24),
                info: .empty(),
                onDidPresent: { presented.fulfill() }
            ),
        ])
        wait(for: [presented], timeout: 2)

        XCTAssertEqual(frame(of: modalViewController, in: subject), CGRect(x: 0, y: 24, width: 400, height: 752))

        // A style can depend on the environment, such as the text size, so the same modal can come back with a new
        // style while the host keeps its size.
        subject.update(modals: [
            PresentableModal(
                viewController: modalViewController,
                presentationStyle: VerticalInsetStyle(inset: 32),
                info: .empty(),
                onDidPresent: nil
            ),
        ])
        subject.view.layoutIfNeeded()

        XCTAssertEqual(frame(of: modalViewController, in: subject), CGRect(x: 0, y: 32, width: 400, height: 736))
    }

    private func frame(of viewController: UIViewController, in subject: UIViewController) -> CGRect {
        viewController.view.convert(viewController.view.bounds, to: subject.view)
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

/// A full-width style inset from the top and bottom of the container.
private struct VerticalInsetStyle: ModalPresentationStyle {
    var inset: CGFloat

    func behaviorPreferences(for context: ModalBehaviorContext) -> ModalBehaviorPreferences {
        ModalBehaviorPreferences(usesPreferredContentSize: false)
    }

    func displayValues(for context: ModalPresentationContext) -> ModalDisplayValues {
        ModalDisplayValues(frame: frame(in: context))
    }

    func enterTransitionValues(for context: ModalPresentationContext) -> ModalTransitionValues {
        ModalTransitionValues(frame: frame(in: context))
    }

    func exitTransitionValues(for context: ModalPresentationContext) -> ModalTransitionValues {
        ModalTransitionValues(frame: frame(in: context))
    }

    private func frame(in context: ModalPresentationContext) -> CGRect {
        context.containerCoordinateSpace.bounds.insetBy(dx: 0, dy: inset)
    }
}
