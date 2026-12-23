import UIKit.UIGestureRecognizerSubclass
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

    // MARK: - Interactive dismissal

    func test_cancelled_swipe_does_not_call_onDidPresent_again() {
        let subject = ModalPresentationViewController(content: UIViewController())
        let window = show(subject)
        defer { hide(window) }

        let sheet = UIViewController()
        let presented = expectation(description: "presented")
        let presentedAgain = expectation(description: "presented again")
        presentedAgain.isInverted = true
        var presentCount = 0

        subject.update(modals: [
            PresentableModal(
                viewController: sheet,
                presentationStyle: SwipeableSheetStyle(onDismiss: {}),
                info: .empty(),
                onDidPresent: {
                    presentCount += 1
                    (presentCount == 1 ? presented : presentedAgain).fulfill()
                }
            ),
        ])
        wait(for: [presented], timeout: 2)

        let shownFrame = frame(of: sheet, in: subject)

        // A short drag released without velocity springs the sheet back. Callers do work in `onDidPresent`, such as
        // presenting their content, that must happen once.
        let pan = FakePanGestureRecognizer()
        pan.begin(subject)
        pan.move(subject, by: 40)
        XCTAssertGreaterThan(frame(of: sheet, in: subject).minY, shownFrame.minY, "The drag should move the sheet")
        pan.end(subject, velocity: 0)
        XCTAssertEqual(frame(of: sheet, in: subject), shownFrame, "The sheet should spring back")

        wait(for: [presentedAgain], timeout: 1)
    }

    func test_drag_settles_when_the_style_stops_allowing_swipes_mid_drag() {
        let subject = ModalPresentationViewController(content: UIViewController())
        let window = show(subject)
        defer { hide(window) }

        let sheet = UIViewController()
        let presented = expectation(description: "presented")
        subject.update(modals: [
            PresentableModal(
                viewController: sheet,
                presentationStyle: SwipeableSheetStyle(onDismiss: {}),
                info: .empty(),
                onDidPresent: { presented.fulfill() }
            ),
        ])
        wait(for: [presented], timeout: 2)
        let shownFrame = frame(of: sheet, in: subject)

        let pan = FakePanGestureRecognizer()
        pan.begin(subject)
        pan.move(subject, by: 100)

        // The owner replaces the style while the finger is down, so the host disables its pan gesture and UIKit
        // cancels it. The cancellation must still settle the sheet.
        subject.update(modals: [
            PresentableModal(
                viewController: sheet,
                presentationStyle: SwipeableSheetStyle(onDismiss: nil),
                info: .empty(),
                onDidPresent: nil
            ),
        ])
        pan.cancel(subject)

        XCTAssertEqual(frame(of: sheet, in: subject), shownFrame)
    }

    func test_swipe_while_a_sheet_exits_does_not_move_the_modal_beneath_it() {
        let subject = ModalPresentationViewController(content: UIViewController())
        let window = show(subject)
        defer { hide(window) }

        let base = UIViewController()
        let basePresented = expectation(description: "base presented")
        let basePresentedAgain = expectation(description: "base presented again")
        basePresentedAgain.isInverted = true
        var basePresentCount = 0

        let baseModal = PresentableModal(
            viewController: base,
            presentationStyle: SlidingFullStyle(),
            info: .empty(),
            onDidPresent: {
                basePresentCount += 1
                (basePresentCount == 1 ? basePresented : basePresentedAgain).fulfill()
            }
        )
        subject.update(modals: [baseModal])
        wait(for: [basePresented], timeout: 2)

        let sheetPresented = expectation(description: "sheet presented")
        subject.update(modals: [
            baseModal,
            PresentableModal(
                viewController: UIViewController(),
                presentationStyle: SwipeableSheetStyle(onDismiss: {}),
                info: .empty(),
                onDidPresent: { sheetPresented.fulfill() }
            ),
        ])
        wait(for: [sheetPresented], timeout: 2)

        // Swipe the sheet away. Its owner removes it in a later update, so it stays in the host's list while it exits.
        let pan = FakePanGestureRecognizer()
        pan.drag(subject, by: 300, releaseVelocity: 5000)
        XCTAssertIdentical(subject.topmostPresentation?.viewController, base, "The sheet should be exiting")

        // A second swipe before that update must not drag the base modal, whose style doesn't allow swiping it away.
        pan.begin(subject)
        pan.move(subject, by: 200)
        XCTAssertEqual(frame(of: base, in: subject), subject.view.bounds)
        pan.end(subject, velocity: 0)

        wait(for: [basePresentedAgain], timeout: 1)
    }

    private func show(_ subject: UIViewController) -> UIWindow {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 400, height: 800))
        window.rootViewController = subject
        window.makeKeyAndVisible()
        return window
    }

    private func hide(_ window: UIWindow) {
        window.resignKey()
        window.isHidden = true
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

/// A sheet over the bottom half of the container that the user can swipe down to dismiss.
///
/// A `nil` `onDismiss` keeps the same frames but doesn't allow swiping.
private struct SwipeableSheetStyle: ModalPresentationStyle {
    var onDismiss: (() -> Void)?

    func behaviorPreferences(for context: ModalBehaviorContext) -> ModalBehaviorPreferences {
        ModalBehaviorPreferences(
            interactiveDismiss: onDismiss.map { .swipeDown(onDismiss: $0) } ?? .disabled,
            usesPreferredContentSize: false
        )
    }

    func displayValues(for context: ModalPresentationContext) -> ModalDisplayValues {
        ModalDisplayValues(frame: shownFrame(in: context))
    }

    func enterTransitionValues(for context: ModalPresentationContext) -> ModalTransitionValues {
        ModalTransitionValues(frame: hiddenFrame(in: context))
    }

    func exitTransitionValues(for context: ModalPresentationContext) -> ModalTransitionValues {
        ModalTransitionValues(frame: hiddenFrame(in: context))
    }

    private func shownFrame(in context: ModalPresentationContext) -> CGRect {
        let bounds = context.containerCoordinateSpace.bounds
        return CGRect(x: 0, y: bounds.midY, width: bounds.width, height: bounds.height / 2)
    }

    private func hiddenFrame(in context: ModalPresentationContext) -> CGRect {
        shownFrame(in: context).offsetBy(dx: 0, dy: context.containerCoordinateSpace.bounds.height / 2)
    }
}

/// A full-screen style that slides in from the bottom and can't be swiped away.
private struct SlidingFullStyle: ModalPresentationStyle {
    func behaviorPreferences(for context: ModalBehaviorContext) -> ModalBehaviorPreferences {
        ModalBehaviorPreferences(usesPreferredContentSize: false)
    }

    func displayValues(for context: ModalPresentationContext) -> ModalDisplayValues {
        ModalDisplayValues(frame: context.containerCoordinateSpace.bounds)
    }

    func enterTransitionValues(for context: ModalPresentationContext) -> ModalTransitionValues {
        ModalTransitionValues(frame: hiddenFrame(in: context))
    }

    func exitTransitionValues(for context: ModalPresentationContext) -> ModalTransitionValues {
        ModalTransitionValues(frame: hiddenFrame(in: context))
    }

    private func hiddenFrame(in context: ModalPresentationContext) -> CGRect {
        let bounds = context.containerCoordinateSpace.bounds
        return bounds.offsetBy(dx: 0, dy: bounds.height)
    }
}

/// Drives the host's pan handler directly, since tests can't synthesize touches.
private final class FakePanGestureRecognizer: UIPanGestureRecognizer {
    private var fakeState: UIGestureRecognizer.State = .possible
    private var fakeTranslation: CGPoint = .zero
    private var fakeVelocity: CGPoint = .zero

    override var state: UIGestureRecognizer.State {
        get { fakeState }
        set { fakeState = newValue }
    }

    override func translation(in view: UIView?) -> CGPoint { fakeTranslation }

    override func velocity(in view: UIView?) -> CGPoint { fakeVelocity }

    func drag(_ subject: ModalPresentationViewController, by distance: CGFloat, releaseVelocity: CGFloat) {
        begin(subject)
        move(subject, by: distance)
        end(subject, velocity: releaseVelocity)
    }

    func begin(_ subject: ModalPresentationViewController) {
        fakeTranslation = .zero
        fakeVelocity = .zero
        send(.began, to: subject)
    }

    func move(_ subject: ModalPresentationViewController, by distance: CGFloat) {
        fakeTranslation = CGPoint(x: 0, y: distance)
        send(.changed, to: subject)
    }

    func end(_ subject: ModalPresentationViewController, velocity: CGFloat) {
        fakeVelocity = CGPoint(x: 0, y: velocity)
        send(.ended, to: subject)
    }

    func cancel(_ subject: ModalPresentationViewController) {
        fakeVelocity = .zero
        send(.cancelled, to: subject)
    }

    private func send(_ state: UIGestureRecognizer.State, to subject: ModalPresentationViewController) {
        fakeState = state
        subject.handlePan(gesture: self)
    }
}
