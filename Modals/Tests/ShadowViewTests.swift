import Testing
import UIKit
@testable import Modals


@Suite(.serialized)
@MainActor
struct ShadowViewTests {

    @Test
    func `The clipping view follows a new frame before layout runs`() {
        let content = UIView()
        let shadow = ShadowView(content: content)
        shadow.frame = CGRect(x: 0, y: 508, width: 390, height: 336)
        shadow.layoutIfNeeded()

        shadow.frame = CGRect(x: 0, y: 474, width: 390, height: 370)

        #expect(shadow.clippingView.frame == CGRect(x: 0, y: 0, width: 390, height: 370))
    }
}
