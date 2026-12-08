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
            // The other host takes over a finished entrance and removes this presentation. Keep the entrance running
            // so that the other host enters the modal again and this presentation stays retained.
            let entrance = try XCTUnwrap(presentation.transitionState.animator)
            entrance.pauseAnimation()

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

    // MARK: - Host transfer

    /// A presented modal must move to another host without replaying its entrance when the old host updates first.
    func test_transfer_after_source_update_continues_presentation() throws {
        try assertTransferContinuesPresentation(sourceUpdatesFirst: true)
    }

    /// A presented modal must move to another host without replaying its entrance when the new host updates first.
    func test_transfer_before_source_update_continues_presentation() throws {
        try assertTransferContinuesPresentation(sourceUpdatesFirst: false)
    }

    /// Moves a presented modal from an outer host to a nested host, as when a size change turns a full-screen modal
    /// that a tab forwarded to the root back into one that the tab presents.
    private func assertTransferContinuesPresentation(sourceUpdatesFirst: Bool) throws {
        let inner = ModalPresentationViewController(content: UIViewController())
        let outer = ModalPresentationViewController(content: inner)
        let handler = TestLogHandler()
        inner.logger = Logger(label: ModalsLogging.defaultLoggerLabel, handler)
        var presentCount = 0
        let content = AppearanceRecordingViewController()
        let modal = modal(for: content, onDidPresent: { presentCount += 1 })

        try show(vc: outer) { outer in
            outer.update(modals: [modal])
            try finishTransition(of: XCTUnwrap(outer.topmostPresentation))
            XCTAssertEqual(presentCount, 1)
            content.events = []

            if sourceUpdatesFirst {
                // Start the old host's exit before the new host asks for the modal.
                outer.update(modals: [])
                inner.update(modals: [modal])
            } else {
                inner.update(modals: [modal])
                outer.update(modals: [])
            }

            // The old host drops its presentation, including the exit's container, overlay, and decorations.
            XCTAssertEqual(outer.view.subviews, [inner.view])
            try assertPresentsWithoutTransition(modal, in: inner)
            XCTAssertEqual(presentCount, 1)

            // UIKit delivers a disappearance caused by a view leaving its window after the next commit. The content
            // must end up appeared, or UIKit stops updating it, for example its safe area.
            RunLoop.main.run(until: Date(timeIntervalSinceNow: 0.1))
            XCTAssertEqual(content.events, [.willDisappear, .didDisappear, .willAppear, .didAppear])
            XCTAssertEqual(
                handler.logs.filter { $0.message.description == "Continuing modal presentation from another presenter" }
                    .map(\.metadata),
                [[
                    "modalViewController": "\(modal.viewController)",
                    "previousPresenterViewController": "\(outer)",
                    "presenterViewController": "\(inner)",
                ]]
            )
            let transition = try XCTUnwrap(handler.logs.compactMap {
                $0.metadata.flatMap(ModalPresentationWillTransitionLogEvent.init(metadata:))
            }.last)
            XCTAssertFalse(transition.animated)
        }
    }

    /// Repeated size changes must keep one presentation of the modal without replaying its entrance.
    func test_rapid_back_and_forth_transfer_continues_presentation() throws {
        let inner = ModalPresentationViewController(content: UIViewController())
        let outer = ModalPresentationViewController(content: inner)
        var presentCount = 0
        let modal = modal(for: AppearanceRecordingViewController(), onDidPresent: { presentCount += 1 })

        try show(vc: outer) { outer in
            outer.update(modals: [modal])
            try finishTransition(of: XCTUnwrap(outer.topmostPresentation))

            // Each move happens before any animation could run.
            inner.update(modals: [modal])
            outer.update(modals: [])
            outer.update(modals: [modal])
            inner.update(modals: [])
            inner.update(modals: [modal])
            outer.update(modals: [])

            XCTAssertEqual(outer.view.subviews, [inner.view])
            try assertPresentsWithoutTransition(modal, in: inner)
            XCTAssertEqual(presentCount, 1)
        }
    }

    /// A first presentation must still animate in and call its completion once.
    func test_initial_presentation_still_enters() throws {
        let subject = ModalPresentationViewController(content: UIViewController())
        var presentCount = 0
        let modal = modal(for: UIViewController(), onDidPresent: { presentCount += 1 })

        try show(vc: subject) { subject in
            subject.update(modals: [modal])
            let presentation = try XCTUnwrap(subject.topmostPresentation)
            guard case .entering = presentation.transitionState else {
                return XCTFail("Expected an entrance, found \(presentation.transitionState)")
            }
            XCTAssertEqual(presentCount, 0)

            try finishTransition(of: presentation)
            XCTAssertEqual(presentCount, 1)
        }
    }

    /// A modal that moves during its entrance must enter again in the new host and complete presentation once.
    func test_transfer_during_entrance_enters_again() throws {
        let inner = ModalPresentationViewController(content: UIViewController())
        let outer = ModalPresentationViewController(content: inner)
        var presentCount = 0
        let modal = modal(for: UIViewController(), onDidPresent: { presentCount += 1 })

        try show(vc: outer) { outer in
            outer.update(modals: [modal])
            // The old host's update interrupts its entrance before the new host asks for the modal.
            outer.update(modals: [])
            inner.update(modals: [modal])

            let presentation = try XCTUnwrap(inner.topmostPresentation)
            guard case .entering = presentation.transitionState else {
                return XCTFail("Expected an entrance, found \(presentation.transitionState)")
            }
            try finishTransition(of: presentation)
            XCTAssertEqual(presentCount, 1)
        }
    }

    /// A modal taken over from a host outside the window, such as a hidden tab, must appear in the new host.
    func test_transfer_from_off_window_host_appears_without_entrance() throws {
        let source = ModalPresentationViewController(content: UIViewController())
        let subject = ModalPresentationViewController(content: UIViewController())
        let content = AppearanceRecordingViewController()
        var presentCount = 0
        let modal = modal(for: content, onDidPresent: { presentCount += 1 })

        source.loadViewIfNeeded()
        source.update(modals: [modal])
        try finishTransition(of: XCTUnwrap(source.topmostPresentation))
        XCTAssertEqual(content.events, [])

        try show(vc: subject) { subject in
            subject.update(modals: [modal])

            XCTAssertFalse(source.hasModals)
            try assertPresentsWithoutTransition(modal, in: subject)
            XCTAssertEqual(content.events, [.willAppear, .didAppear])
            XCTAssertEqual(presentCount, 1)
        }
    }

    /// A modal taken over from another host must still exit and disappear when it's dismissed.
    func test_dismissal_after_transfer_exits() throws {
        let inner = ModalPresentationViewController(content: UIViewController())
        let outer = ModalPresentationViewController(content: inner)
        let content = AppearanceRecordingViewController()
        let modal = modal(for: content)

        try show(vc: outer) { outer in
            outer.update(modals: [modal])
            try finishTransition(of: XCTUnwrap(outer.topmostPresentation))
            inner.update(modals: [modal])
            outer.update(modals: [])
            let presentation = try XCTUnwrap(inner.topmostPresentation)
            content.events = []

            inner.update(modals: [])
            guard case .exiting = presentation.transitionState else {
                return XCTFail("Expected an exit, found \(presentation.transitionState)")
            }
            try finishTransition(of: presentation)

            XCTAssertFalse(inner.hasModals)
            XCTAssertNil(content.view.window)
            XCTAssertEqual(content.events, [.willDisappear, .didDisappear])
        }
    }

    private func assertPresentsWithoutTransition(
        _ modal: PresentableModal,
        in presenter: ModalPresentationViewController,
        file: StaticString = #filePath,
        line: UInt = #line
    ) throws {
        let presentation = try XCTUnwrap(presenter.topmostPresentation, file: file, line: line)
        // The first subview is the presenter's content.
        XCTAssertEqual(Array(presenter.view.subviews.dropFirst()), [presentation.containerView], file: file, line: line)
        XCTAssertEqual(presentation.transitionState, .presented, file: file, line: line)
        XCTAssertTrue(modal.viewController.parent === presentation.containerViewController, file: file, line: line)
        XCTAssertEqual(presentation.presentationView.frame, presenter.view.bounds, file: file, line: line)
        XCTAssertNotNil(modal.viewController.view.window, file: file, line: line)
    }

    private func finishTransition(of presentation: ModalPresentationViewController.Presentation) throws {
        let animator = try XCTUnwrap(presentation.transitionState.animator)
        animator.stopAnimation(false)
        animator.finishAnimation(at: .end)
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

    func modal(for vc: UIViewController, onDidPresent: (() -> Void)? = nil) -> PresentableModal {
        PresentableModal(
            viewController: vc,
            presentationStyle: TestFullScreenStyle(),
            info: .empty(),
            onDidPresent: onDidPresent
        )
    }
}

private final class AppearanceRecordingViewController: UIViewController {
    enum Event {
        case willAppear
        case didAppear
        case willDisappear
        case didDisappear
    }

    var events: [Event] = []

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        events.append(.willAppear)
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        events.append(.didAppear)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        events.append(.willDisappear)
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        events.append(.didDisappear)
    }
}
