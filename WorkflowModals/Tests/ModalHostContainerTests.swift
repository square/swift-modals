import Modals
import TestingSupport
import UIKit
import WorkflowUI
import XCTest
@testable import WorkflowModals

class ModalHostContainerTests: XCTestCase {

    func test_modals_are_presented() {
        let modalScreen = ModalContainer(
            base: EmptyScreen(),
            modals: [
                Modal(
                    key: "original-modal",
                    style: FullScreenModalStyle(),
                    content: EmptyScreen()
                ),
            ]
        )

        let viewController = ModalHostContainer.ViewController(
            screen: .init(
                content: modalScreen,
                toastContainerStyle: .fixture
            ),
            environment: .empty
        )

        let presenter = viewController.modalPresentationController

        show(vc: viewController) { viewController in

            viewController.view.layoutIfNeeded()

            do {
                // Initial modal should be presented
                XCTAssertEqual(viewController.modalPresentationController.presentedViewControllers.count, 1)
            }

            do {
                // Changing the modal should change the presented view controller
                let originalViewController = viewController.modalPresentationController.presentedViewControllers[0]

                let newScreen = ModalContainer(
                    base: EmptyScreen(),
                    modals: [
                        Modal(
                            key: "new-modal",
                            style: FullScreenModalStyle(),
                            content: EmptyScreen()
                        ),
                    ]
                )

                viewController.update(
                    screen: .init(
                        content: newScreen,
                        toastContainerStyle: .fixture
                    )
                )
                viewController.view.layoutIfNeeded()


                XCTAssertNotEqual(
                    originalViewController,
                    presenter.presentedViewControllers[0]
                )

                XCTAssertEqual(presenter.presentedViewControllers.count, 1)
            }

            do {
                // Updating modal with the same key should not change the presented view controller
                let originalViewController = viewController.modalPresentationController.presentedViewControllers[0]

                let newScreen = ModalContainer(
                    base: EmptyScreen(),
                    modals: [
                        Modal(
                            key: "new-modal",
                            style: FullScreenModalStyle(),
                            content: EmptyScreen()
                        ),
                    ]
                )

                viewController.update(
                    screen: .init(
                        content: newScreen,
                        toastContainerStyle: .fixture
                    )
                )
                viewController.view.layoutIfNeeded()

                XCTAssertEqual(
                    originalViewController,
                    presenter.presentedViewControllers[0]
                )

                XCTAssertEqual(presenter.presentedViewControllers.count, 1)
            }

            do {
                // Multiple modals should get presented
                let newScreen = ModalContainer(
                    base: EmptyScreen(),
                    modals: [
                        Modal(
                            key: "new-modal",
                            style: FullScreenModalStyle(),
                            content: EmptyScreen()
                        ),
                        Modal(
                            key: "second-modal",
                            style: FullScreenModalStyle(),
                            content: EmptyScreen()
                        ),
                    ]
                )

                viewController.update(
                    screen: .init(
                        content: newScreen,
                        toastContainerStyle: .fixture
                    )
                )
                viewController.view.layoutIfNeeded()

                XCTAssertEqual(presenter.presentedViewControllers.count, 2)
            }

            do {
                // Removing modals should remove them from being presented
                let newScreen = ModalContainer<EmptyScreen, EmptyScreen>(
                    base: EmptyScreen(),
                    modals: []
                )

                viewController.update(
                    screen: .init(
                        content: newScreen,
                        toastContainerStyle: .fixture
                    )
                )
                viewController.view.layoutIfNeeded()

                XCTAssertTrue(presenter.presentedViewControllers.isEmpty)
            }
        }
    }

    func test_toasts_are_presented() {
        let toastScreen = ToastContainer(
            base: EmptyScreen(),
            toasts: [
                Toast(
                    key: "original-toast",
                    style: ToastPresentationStyleFixture(),
                    content: EmptyScreen(),
                    accessibilityAnnouncement: "Presented toast."
                ),
            ]
        )

        let viewController = ModalHostContainer.ViewController(
            screen: .init(
                content: toastScreen,
                toastContainerStyle: .fixture
            ),
            environment: .empty
        )

        let presenter = viewController.toastPresentationController

        show(vc: viewController) { viewController in

            viewController.view.layoutIfNeeded()

            do {
                // Initial toast should be presented
                XCTAssertEqual(presenter.presentedViewControllers.count, 1)
            }

            do {
                // Changing the toast should change the presented view controller
                let originalViewController = presenter.presentedViewControllers[0]

                let newScreen = ToastContainer(
                    base: EmptyScreen(),
                    toasts: [
                        Toast(
                            key: "new-toast",
                            style: ToastPresentationStyleFixture(),
                            content: EmptyScreen(),
                            accessibilityAnnouncement: "Presented toast."
                        ),
                    ]
                )

                viewController.update(
                    screen: .init(
                        content: newScreen,
                        toastContainerStyle: .fixture
                    )
                )
                viewController.view.layoutIfNeeded()


                XCTAssertNotEqual(
                    originalViewController,
                    presenter.presentedViewControllers[0]
                )

                XCTAssertEqual(presenter.presentedViewControllers.count, 1)
            }

            do {
                // Updating toast with the same key should not change the presented view controller
                let originalViewController = presenter.presentedViewControllers[0]

                let newScreen = ToastContainer(
                    base: EmptyScreen(),
                    toasts: [
                        Toast(
                            key: "new-toast",
                            style: ToastPresentationStyleFixture(),
                            content: EmptyScreen(),
                            accessibilityAnnouncement: "Presented toast."
                        ),
                    ]
                )

                viewController.update(
                    screen: .init(
                        content: newScreen,
                        toastContainerStyle: .fixture
                    )
                )
                viewController.view.layoutIfNeeded()

                XCTAssertEqual(
                    originalViewController,
                    presenter.presentedViewControllers[0]
                )

                XCTAssertEqual(presenter.presentedViewControllers.count, 1)
            }

            do {
                // Multiple toasts should get presented
                let newScreen = ToastContainer(
                    base: EmptyScreen(),
                    toasts: [
                        Toast(
                            key: "new-toast",
                            style: ToastPresentationStyleFixture(),
                            content: EmptyScreen(),
                            accessibilityAnnouncement: "Presented toast."
                        ),
                        Toast(
                            key: "second-toast",
                            style: ToastPresentationStyleFixture(),
                            content: EmptyScreen(),
                            accessibilityAnnouncement: "Presented toast."
                        ),
                    ]
                )

                viewController.update(
                    screen: .init(
                        content: newScreen,
                        toastContainerStyle: .fixture
                    )
                )
                viewController.view.layoutIfNeeded()

                XCTAssertEqual(presenter.presentedViewControllers.count, 2)
            }

            do {
                // Removing toasts should remove them from being presented
                let newScreen = ToastContainer<EmptyScreen, EmptyScreen>(
                    base: EmptyScreen(),
                    toasts: []
                )

                viewController.update(
                    screen: .init(
                        content: newScreen,
                        toastContainerStyle: .fixture
                    )
                )
                viewController.view.layoutIfNeeded()

                XCTAssertTrue(presenter.presentedViewControllers.isEmpty)
            }
        }
    }

    func test_unique_key_presentation_filter() {
        enum PresentedModal: UniqueModalInfoKey {}
        enum ForwardedModal: UniqueModalInfoKey {}

        final class ParentController: UIViewController, ModalHost {
            var updates: Int = 0

            func setNeedsModalUpdate() {
                updates += 1
            }
        }

        let modalScreen = ModalContainer(
            base: EmptyScreen(),
            modals: [
                Modal(
                    key: "presented-modal",
                    style: FullScreenModalStyle(),
                    info: .empty().setting(uniqueKey: PresentedModal.self),
                    content: ModalContainer(
                        base: EmptyScreen(),
                        modals: [
                            Modal(
                                key: "nested-in-presented",
                                style: FullScreenModalStyle(),
                                info: .empty().setting(uniqueKey: ForwardedModal.self),
                                screen: EmptyScreen()
                            ),
                        ]
                    )
                ),
                Modal(
                    key: "forwarded-modal",
                    style: FullScreenModalStyle(),
                    info: .empty().setting(uniqueKey: ForwardedModal.self),
                    content: ModalContainer(
                        base: EmptyScreen(),
                        modals: [
                            Modal(
                                key: "nested-in-forwarded",
                                style: FullScreenModalStyle(),
                                info: .empty().setting(uniqueKey: ForwardedModal.self),
                                screen: EmptyScreen()
                            ),
                        ]
                    )
                ),
            ]
        )

        let parent = ParentController()

        let child = ModalHostContainer.ViewController(
            screen: .init(
                content: modalScreen,
                toastContainerStyle: .fixture,
                presentationFilter: .containsUniqueKey(PresentedModal.self)
            ),
            environment: .empty
        )

        parent.addChild(child)

        do {
            child.view.layoutIfNeeded()

            // Presented modal is removed from aggregation. Forwarded modals remain.
            let aggregated = child.aggregateModals().modals
            XCTAssertEqual(aggregated.count, 3)
            XCTAssert(aggregated.allSatisfy { $0.info.contains(ForwardedModal.self) })

            // Parent update was invoked at least once. Aggregation includes the forwarded modals.
            XCTAssertGreaterThanOrEqual(parent.updates, 1)
            let parentAggregated = parent.aggregateModals().modals
            XCTAssertEqual(parentAggregated.count, 3)
            XCTAssert(parentAggregated.allSatisfy { $0.info.contains(ForwardedModal.self) })

            // Child has presented only its filtered modal.
            XCTAssertEqual(child.modalPresentationController.presentedViewControllers.count, 1)
        }
    }

    func test_custom_presentation_filter_receives_host_context() {
        enum PresentedModal: UniqueModalInfoKey {}

        final class ParentController: UIViewController, ModalHost {
            func setNeedsModalUpdate() {}
        }

        var hosts: [UIViewController] = []

        let modalScreen = ModalContainer(
            base: EmptyScreen(),
            modals: [
                Modal(
                    key: "presented-modal",
                    style: FullScreenModalStyle(),
                    info: .empty().setting(uniqueKey: PresentedModal.self),
                    screen: EmptyScreen()
                ),
                Modal(
                    key: "forwarded-modal",
                    style: FullScreenModalStyle(),
                    info: .empty(),
                    screen: EmptyScreen()
                ),
            ]
        )

        let parent = ParentController()

        let child = ModalHostContainer.ViewController(
            screen: .init(
                content: modalScreen,
                toastContainerStyle: .fixture,
                presentationFilter: ModalPresentationFilter(
                    identifier: "custom",
                    presentsModalLocally: { modal, context in
                        hosts.append(context.host)
                        return modal.info.contains(PresentedModal.self)
                    },
                    presentsToastLocally: { _, _ in false }
                )
            ),
            environment: .empty
        )

        parent.addChild(child)
        child.view.layoutIfNeeded()

        let aggregated = child.aggregateModals().modals
        XCTAssertEqual(aggregated.count, 1)
        XCTAssertFalse(aggregated.contains { $0.info.contains(PresentedModal.self) })
        XCTAssertEqual(child.modalPresentationController.presentedViewControllers.count, 1)

        XCTAssertFalse(hosts.isEmpty)
        XCTAssertTrue(hosts.allSatisfy { $0 === child })
    }

    func test_attaching_forwarding_host_invalidates_ancestor_for_existing_toast() {
        let innerHost = makeToastHost()
        let outerHost = makeToastHost()

        let lifetime = innerHost.content.toastPresenter.present(
            UIViewController(),
            style: .init(ToastPresentationStyleFixture()),
            accessibilityAnnouncement: "Toast."
        )
        defer { lifetime.dismiss() }

        innerHost.view.layoutIfNeeded()
        XCTAssertEqual(innerHost.toastPresentationController.presentedViewControllers.count, 1)

        show(vc: outerHost) { outerHost in
            XCTAssertTrue(outerHost.toastPresentationController.presentedViewControllers.isEmpty)

            nest(innerHost, in: outerHost)
            outerHost.view.layoutIfNeeded()

            XCTAssertTrue(innerHost.toastPresentationController.presentedViewControllers.isEmpty)
            XCTAssertEqual(outerHost.toastPresentationController.presentedViewControllers.count, 1)
        }
    }

    func test_removing_forwarding_host_invalidates_ancestor_for_toast() {
        let innerHost = makeToastHost()
        let outerHost = makeToastHost()
        nest(innerHost, in: outerHost)

        let lifetime = innerHost.content.toastPresenter.present(
            UIViewController(),
            style: .init(ToastPresentationStyleFixture()),
            accessibilityAnnouncement: "Toast."
        )
        defer { lifetime.dismiss() }

        show(vc: outerHost) { outerHost in
            innerHost.view.layoutIfNeeded()
            XCTAssertEqual(outerHost.toastPresentationController.presentedViewControllers.count, 1)

            innerHost.willMove(toParent: nil)
            innerHost.view.removeFromSuperview()
            innerHost.removeFromParent()
            innerHost.view.layoutIfNeeded()
            outerHost.view.layoutIfNeeded()

            XCTAssertEqual(innerHost.content.aggregateModals().toasts.count, 1)
            XCTAssertEqual(innerHost.toastPresentationController.presentedViewControllers.count, 1)
            XCTAssertTrue(outerHost.toastPresentationController.presentedViewControllers.isEmpty)
        }
    }

    func test_removing_ancestor_of_forwarding_host_invalidates_outer_host_for_toast() {
        let innerHost = makeToastHost()
        let outerHost = makeToastHost()

        let container = UIViewController()
        container.addChild(innerHost)
        container.view.addSubview(innerHost.view)
        innerHost.didMove(toParent: container)
        nest(container, in: outerHost)

        let lifetime = innerHost.content.toastPresenter.present(
            UIViewController(),
            style: .init(ToastPresentationStyleFixture()),
            accessibilityAnnouncement: "Toast."
        )
        defer { lifetime.dismiss() }

        show(vc: outerHost) { outerHost in
            innerHost.view.layoutIfNeeded()
            XCTAssertEqual(outerHost.toastPresentationController.presentedViewControllers.count, 1)

            container.willMove(toParent: nil)
            container.view.removeFromSuperview()
            container.removeFromParent()
            outerHost.view.layoutIfNeeded()

            XCTAssertEqual(innerHost.content.aggregateModals().toasts.count, 1)
            XCTAssertTrue(outerHost.toastPresentationController.presentedViewControllers.isEmpty)
        }
    }

    func test_changing_forwarding_ancestor_invalidates_former_and_current_hosts() {
        let innerHost = makeToastHost()
        let container = UIViewController()
        let formerOuterHost = makeToastHost()
        let currentOuterHost = makeToastHost()

        formerOuterHost.content.addChild(container)
        container.didMove(toParent: formerOuterHost.content)
        container.addChild(innerHost)
        innerHost.didMove(toParent: container)

        let lifetime = innerHost.content.toastPresenter.present(
            UIViewController(),
            style: .init(ToastPresentationStyleFixture()),
            accessibilityAnnouncement: "Toast."
        )
        defer { lifetime.dismiss() }

        formerOuterHost.view.layoutIfNeeded()
        currentOuterHost.view.layoutIfNeeded()
        XCTAssertEqual(formerOuterHost.toastPresentationController.presentedViewControllers.count, 1)
        XCTAssertTrue(currentOuterHost.toastPresentationController.presentedViewControllers.isEmpty)

        // Reparent an intermediate container without loading or moving the inner host's view.
        // Its next modal update must invalidate both the cached and newly resolved ancestors.
        container.willMove(toParent: nil)
        container.removeFromParent()
        currentOuterHost.content.addChild(container)
        container.didMove(toParent: currentOuterHost.content)
        XCTAssertFalse(innerHost.isViewLoaded)

        innerHost.setNeedsModalUpdate()
        formerOuterHost.view.layoutIfNeeded()
        currentOuterHost.view.layoutIfNeeded()

        XCTAssertTrue(formerOuterHost.toastPresentationController.presentedViewControllers.isEmpty)
        XCTAssertEqual(currentOuterHost.toastPresentationController.presentedViewControllers.count, 1)
        XCTAssertEqual(innerHost.content.aggregateModals().toasts.count, 1)
    }

    func test_stopping_forwarding_invalidates_former_ancestor_for_modal() {
        let innerHost = makeModalFilteringHost()
        let outerHost = makeToastHost()
        nest(innerHost, in: outerHost)

        let lifetime = innerHost.content.modalPresenter.present(
            UIViewController(),
            style: .init(FullScreenModalStyle()),
            info: .empty(),
            completion: nil
        )
        defer { lifetime.dismiss() }

        show(vc: outerHost) { outerHost in
            innerHost.view.layoutIfNeeded()
            XCTAssertTrue(innerHost.modalPresentationController.presentedViewControllers.isEmpty)
            XCTAssertEqual(outerHost.modalPresentationController.presentedViewControllers.count, 1)

            innerHost.update(
                screen: .init(
                    content: EmptyScreen(),
                    toastContainerStyle: .fixture,
                    presentationFilter: nil
                )
            )
            innerHost.view.layoutIfNeeded()
            outerHost.view.layoutIfNeeded()

            XCTAssertEqual(innerHost.modalPresentationController.presentedViewControllers.count, 1)
            XCTAssertTrue(outerHost.modalPresentationController.presentedViewControllers.isEmpty)
        }
    }

    func test_preferredContentSize() {
        struct TestScreen: Screen {

            func viewControllerDescription(environment: ViewEnvironment) -> ViewControllerDescription {
                SquareViewController.description(for: self, environment: environment)
            }

            class SquareViewController: ScreenViewController<TestScreen> {
                override func viewDidLayoutSubviews() {
                    super.viewDidLayoutSubviews()

                    let preferredContentSize = CGSize(width: view.frame.width, height: view.frame.width)
                    if preferredContentSize != self.preferredContentSize {
                        self.preferredContentSize = preferredContentSize
                    }
                }
            }
        }

        let hostContainer = ModalHostContainer.ViewController(
            screen: .init(
                content: TestScreen(),
                toastContainerStyle: .fixture
            ),
            environment: .empty
        )

        var axisSize: CGFloat = 100
        hostContainer.view.frame.size = .init(width: axisSize, height: 0)
        hostContainer.view.layoutIfNeeded()
        XCTAssertEqual(hostContainer.preferredContentSize, CGSize(width: axisSize, height: axisSize))

        axisSize = 200
        hostContainer.view.frame.size = .init(width: axisSize, height: 0)
        hostContainer.view.layoutIfNeeded()
        XCTAssertEqual(hostContainer.preferredContentSize, CGSize(width: axisSize, height: axisSize))
    }

    func test_host_toast_presenter_presents_from_content() {
        let viewController = ModalHostContainer.ViewController(
            screen: .init(
                content: EmptyScreen(),
                toastContainerStyle: .fixture
            ),
            environment: .empty
        )

        let host: HostToastPresenting = viewController

        let lifetime = host.contentToastPresenter.present(
            UIViewController(),
            style: .init(ToastPresentationStyleFixture()),
            accessibilityAnnouncement: "Toast."
        )

        // The toast is owned by the host's content, making it visible to the host's aggregation.
        XCTAssertEqual(viewController.content.aggregateModals().toasts.count, 1)

        show(vc: viewController) { viewController in
            XCTAssertTrue(viewController.toastPresentationController.hasVisiblePresentations)

            lifetime.dismiss()
            XCTAssertEqual(viewController.content.aggregateModals().toasts.count, 0)
        }
    }

    func test_nested_host_toast_presenter_forwards_to_ancestor_by_default() throws {
        let innerHost = makeToastHost()
        let outerHost = makeToastHost()
        nest(innerHost, in: outerHost)

        let resolvedHost = try XCTUnwrap(innerHost.content.modalHost as? HostToastPresenting)
        XCTAssertTrue((resolvedHost as? UIViewController) === innerHost)
        XCTAssertTrue((innerHost.content.rootModalHost as? UIViewController) === outerHost)

        let lifetime = resolvedHost.contentToastPresenter.present(
            UIViewController(),
            style: .init(ToastPresentationStyleFixture()),
            accessibilityAnnouncement: "Toast."
        )
        defer { lifetime.dismiss() }

        show(vc: outerHost) { outerHost in
            innerHost.view.layoutIfNeeded()

            XCTAssertTrue(innerHost.toastPresentationController.presentedViewControllers.isEmpty)
            XCTAssertEqual(outerHost.toastPresentationController.presentedViewControllers.count, 1)
        }
    }

    func test_nested_host_toast_presenter_presents_locally_without_passthrough() {
        let innerHost = makeToastHost(shouldPassthroughToasts: false)
        let outerHost = makeToastHost()
        nest(innerHost, in: outerHost)

        let lifetime = innerHost.contentToastPresenter.present(
            UIViewController(),
            style: .init(ToastPresentationStyleFixture()),
            accessibilityAnnouncement: "Toast."
        )
        defer { lifetime.dismiss() }

        show(vc: outerHost) { outerHost in
            innerHost.view.layoutIfNeeded()

            XCTAssertEqual(innerHost.toastPresentationController.presentedViewControllers.count, 1)
            XCTAssertTrue(outerHost.toastPresentationController.presentedViewControllers.isEmpty)
        }
    }

    func test_window_entry_reapplies_filter_after_off_window_layout() {
        let host = ModalHostContainer.ViewController(
            screen: .init(
                content: EmptyScreen(),
                toastContainerStyle: .fixture,
                presentationFilter: ModalPresentationFilter(
                    identifier: "window",
                    presentsModalLocally: { _, context in context.host.viewIfLoaded?.window == nil },
                    presentsToastLocally: { _, context in context.host.viewIfLoaded?.window == nil }
                )
            ),
            environment: .empty
        )
        let superHost = makeToastHost()
        nest(host, in: superHost)
        let modal = UIViewController()
        let lifetime = host.content.modalPresenter.present(modal, style: .init { _ in FullScreenModalStyle() })
        defer { lifetime.dismiss() }

        host.setNeedsModalUpdate()
        host.view.layoutIfNeeded()
        XCTAssertEqual(host.modalPresentationController.presentedViewControllers, [modal])

        show(vc: superHost) { superHost in
            superHost.view.layoutIfNeeded()
            host.view.layoutIfNeeded()
            superHost.view.layoutIfNeeded()

            XCTAssertTrue(host.modalPresentationController.presentedViewControllers.isEmpty)
            XCTAssertEqual(superHost.modalPresentationController.presentedViewControllers, [modal])
        }
    }

    private func makeToastHost(
        shouldPassthroughToasts: Bool = true
    ) -> ModalHostContainer<EmptyScreen>.ViewController {
        ModalHostContainer.ViewController(
            screen: .init(
                content: EmptyScreen(),
                toastContainerStyle: .fixture,
                shouldPassthroughToasts: shouldPassthroughToasts
            ),
            environment: .empty
        )
    }

    private func makeModalFilteringHost() -> ModalHostContainer<EmptyScreen>.ViewController {
        ModalHostContainer.ViewController(
            screen: .init(
                content: EmptyScreen(),
                toastContainerStyle: .fixture,
                presentationFilter: .containsUniqueKey(ForwardingTestModalInfoKey.self)
            ),
            environment: .empty
        )
    }

    private func nest(
        _ child: UIViewController,
        in outerHost: ModalHostContainer<EmptyScreen>.ViewController
    ) {
        outerHost.content.addChild(child)
        outerHost.content.view.addSubview(child.view)
        child.didMove(toParent: outerHost.content)
    }
}

private enum ForwardingTestModalInfoKey: UniqueModalInfoKey {}
