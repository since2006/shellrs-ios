import Observation
import SwiftUI
import Testing
import UIKit

@testable import ShellRS

@MainActor
@Suite(.serialized)
struct PresentationContinuityTests {
    @Test func aFormAndItsTypedTextSurviveReplacingTheLayoutBranch() async throws {
        let test = try TestCore()
        let model = AppModel(core: test.core, deviceName: "Duo")
        let size = WindowSize()
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let controller = UIHostingController(rootView: Harness(model: model, size: size))
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let form = HostForm(model, .new(group: nil))
        model.hostListState.forms.open(form)
        try await waitUntil("the form's fields appear") {
            !fields(in: controller.view).isEmpty
        }
        let field = try #require(fields(in: controller.view).first)
        field.becomeFirstResponder()
        field.text = "unfinished-host-name"
        field.sendActions(for: .editingChanged)
        try await waitUntil("the form has it") { form.name == "unfinished-host-name" }

        let shown = { self.fields(in: controller.view).contains { $0.text == "unfinished-host-name" } }
        size.width = 900
        try await waitUntil("the wide shell shows it beside the hosts") { model.isWide && shown() }
        #expect(model.hostListState.forms.form === form)
        size.width = 350
        try await waitUntil("the compact shell shows it again") { !model.isWide && shown() }
        #expect(model.hostListState.forms.form === form)
        model.hostListState.forms.close()
    }

    private func fields(in view: UIView) -> [UITextField] {
        (view as? UITextField).map { [$0] } ?? view.subviews.flatMap { fields(in: $0) }
    }

    @Observable final class WindowSize {
        var width = 350.0
    }

    private struct Harness: View {
        let model: AppModel
        let size: WindowSize

        var body: some View {
            RootView()
                .environment(model)
                .environment(\.horizontalSizeClass, size.width > 600 ? .regular : .compact)
                .frame(width: size.width, height: 600)
        }
    }
}
