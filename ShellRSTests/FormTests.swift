import Foundation
import ShellRSCore
import Testing

@testable import ShellRS

/// The forms as the pages keep them: what they hold, what is wrong with it
/// and when it is said, and leaving them.
@MainActor
struct FormTests {
    let test: TestCore
    let model: AppModel

    init() throws {
        test = try TestCore()
        let defaults = try #require(UserDefaults(suiteName: "FormTests.\(UUID().uuidString)"))
        model = AppModel(core: test.core, deviceName: "Test", defaults: defaults)
    }

    private final class Step: OpenForm {
        var typed: Bool
        let earlier: OpenForm?
        var ended = 0

        init(typed: Bool = false, before: OpenForm? = nil) {
            self.typed = typed
            earlier = before
        }

        override var changed: Bool { typed }
        override var before: OpenForm? { earlier }
        override func end() { ended += 1 }
    }

    @Test func leavingAsksOnlyWhereSomethingTypedWouldBeLost() {
        let slot = FormSlot()
        let form = Step()
        slot.open(form)
        #expect(slot.goesWithASwipe)
        slot.back()
        #expect(slot.form == nil)
        #expect(form.ended == 1)

        let typed = Step(typed: true)
        slot.open(typed)
        #expect(!slot.goesWithASwipe)
        var went = false
        slot.leave { went = true }
        #expect(slot.form === typed)
        #expect(!went)
        // The user agrees: it goes, and what was wanted follows.
        #expect(slot.question?.answers.count == 1)
        slot.question?.answers.first?.action()
        #expect(slot.form == nil)
        #expect(went)

        // Another opened over it asks as well; one at work stays.
        slot.open(typed)
        slot.open(form)
        #expect(slot.form === typed)
        typed.typed = false
        typed.busy = true
        slot.leave()
        #expect(slot.form === typed)
    }

    @Test func aStepGoesBackToTheOneBeforeWithoutAsking() {
        let slot = FormSlot()
        let first = Step(typed: true)
        let second = Step(typed: true, before: first)
        slot.open(first)
        slot.step(second)
        slot.back()
        #expect(slot.form === first)
        #expect(second.ended == 1)
        #expect(first.ended == 0)
        // Left from the second, what was typed in the first is lost too.
        slot.step(Step(before: first))
        slot.leave()
        #expect(slot.form?.leaving != nil)
        slot.close()
        #expect(slot.form == nil)
        #expect(first.ended == 1)
    }

    @Test func aFieldIsSaidOnceLeftWithSomethingInItOrWhenSaving() {
        let form = HostForm(model, .new(group: nil))
        form.checks.left(.address)
        #expect(form.checks.of(.address) == nil)
        form.port = "99999"
        #expect(form.checks.of(.port) == nil)
        form.checks.left(.port)
        #expect(form.checks.of(.port) != nil)
        form.port = "2222"
        #expect(form.checks.of(.port) == nil)

        form.save { _ in Issue.record("saved") }
        #expect(form.checks.wanted == .address)
        #expect(form.checks.of(.address) != nil)
        form.address = "web.example.com"
        #expect(form.checks.of(.address) == nil)
    }

    @Test func aHostIsSavedWithWhatChanged() async throws {
        let new = HostForm(model, .new(group: nil))
        #expect(!new.changed)
        new.address = " web.example.com "
        new.password = "pw"
        new.onStatus = true
        #expect(new.changed)
        var id: UInt64?
        new.save { id = $0 }
        try await waitUntil("saved") { id != nil && !new.busy }
        let newID = try #require(id)
        let host = try #require(model.hosts.host(newID))
        #expect(host.address == "web.example.com")
        #expect(model.status.isShown(host))

        let edit = HostForm(model, .edit(host))
        try await waitUntil("the password read") { edit.password == "pw" }
        #expect(!edit.changed)
        edit.password = ""
        #expect(edit.changed)
        id = nil
        edit.save { id = $0 }
        try await waitUntil("saved") { id != nil }
        #expect(await model.hosts.savedSecret(.hostPassword(host: host.id)) == nil)
    }

    @Test func telnetTakesItsUsualPortAndOnlyAPassword() async throws {
        let password = try await model.hosts.saveCredential(
            id: nil, draft: CredentialDraft(name: "root", kind: .password, user: "root"),
            key: .keep(passphrase: .keep), password: .set(value: "pw"))
        let form = HostForm(model, .new(group: nil))
        form.auth = .credential
        form.credential = password
        form.become(.telnet)
        #expect(form.port == "23")
        #expect(form.credential == password)
        form.port = "2323"
        form.become(.ssh)
        #expect(form.port == "2323")
    }

    @Test func aJumpHostIsNeitherItselfNorTakenTwice() async throws {
        let a = try await model.hosts.save(id: nil, draft: draft(name: "a"), password: .keep)
        let b = try await model.hosts.save(id: nil, draft: draft(name: "b"), password: .keep)
        let c = try await model.hosts.save(id: nil, draft: draft(name: "c"), password: .keep)
        let first = try #require(model.hosts.host(a))
        let form = HostForm(model, .edit(first))
        form.routeKind = .jump
        #expect(!form.checks.pass())
        #expect(form.checks.wanted == .jumps)
        #expect(Set(form.jumpsToAdd.map(\.id)) == [b, c])
        form.jumps.append(.init(host: b))
        #expect(form.jumpsToAdd.map(\.id) == [c])
        #expect(form.checks.pass())
        // Deleted meanwhile, it stands in the way.
        let second = try #require(model.hosts.host(b))
        try model.hosts.delete(second)
        #expect(!form.checks.pass())
    }

    @Test func aKeyIsMadeForTheFormAndSavedWithIt() async throws {
        let form = CredentialForm(model, .new(generate: true))
        #expect(form.source == .generate)
        #expect(!form.changed)
        form.name = "deploy"
        try await waitUntil("made") { form.newKey != nil }
        #expect(form.newKey?.publicKey(comment: form.comment).hasSuffix("deploy") == true)
        var id: UInt64?
        form.save { id = $0 }
        try await waitUntil("saved") { id != nil }
        let newID = try #require(id)
        let saved = try #require(model.hosts.credential(newID))
        #expect(saved.kind == .key)

        let edit = CredentialForm(model, .edit(saved))
        #expect(edit.source == .kept)
        try await waitUntil("the public key") { edit.publicKey != nil }
        #expect(!edit.changed)
        edit.choose(.paste)
        edit.keyText = "not a key"
        #expect(edit.changed)
        #expect(!edit.checks.pass())
        edit.end()
    }

    @Test func aLoginIsCheckedFieldByField() {
        let form = SyncLoginForm(model.sync, .webDav, signingIn: nil)
        form.url = "dav.example.com"
        form.checks.left(.url)
        #expect(form.checks.of(.url) != nil)
        #expect(form.checks.of(.password) == nil)
        form.url = "https://dav.example.com/ShellRS"
        #expect(form.checks.of(.url) == nil)
        #expect(!form.checks.pass())
        #expect(form.checks.wanted == .username)
        form.username = "deploy"
        form.password = "pw"
        #expect(form.checks.pass())

        let bucket = SyncLoginForm(model.sync, .s3, signingIn: nil)
        #expect(bucket.prefix == "ShellRS")
        #expect(!bucket.changed)
        #expect(!bucket.checks.pass())
        #expect(bucket.checks.wanted == .endpoint)
        for field in [SyncLoginForm.Field.endpoint, .bucket, .accessKey, .secretKey] {
            #expect(bucket.checks.of(field) != nil, "\(field)")
        }
    }

    @Test func aWrongSyncPasswordIsSaidAtItsField() async throws {
        let folder = test.folder.appending(path: "Sync", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let location = SyncLocation.folder(path: folder.path)
        let create = SyncPasswordForm(model.sync, PasswordStep(purpose: .create, location: location))
        create.password = "correct horse battery"
        create.repeated = "correct horse"
        #expect(!create.checks.pass())
        #expect(create.checks.wanted == .repeated)
        create.repeated = create.password
        let slot = FormSlot()
        slot.open(create)
        create.commit(slot)
        try await waitUntil("set up") { slot.form == nil && !model.sync.busy }

        let other = try TestCore(name: "Other")
        let there = AppModel(core: other.core, deviceName: "Other")
        let join = SyncPasswordForm(
            there.sync, PasswordStep(purpose: .join(.first), location: location))
        slot.open(join)
        join.password = "wrong horse battery"
        join.commit(slot)
        try await waitUntil("refused") { join.checks.of(.password) != nil && !join.busy }
        #expect(slot.form === join)
        #expect(join.trouble == nil)
        join.password = "correct horse battery"
        #expect(join.checks.of(.password) == nil)
        join.commit(slot)
        try await waitUntil("joined") { slot.form == nil && !there.sync.busy }
    }

    @Test func onlyASetupCodeIsGoneOnWith() {
        let slot = FormSlot()
        let scan = SyncScanForm(model.sync)
        slot.open(scan)
        // In front of the camera, another code is not a word; pasted, it is.
        #expect(!scan.use("https://example.com", scanned: true, slot))
        #expect(scan.problem == nil)
        #expect(!scan.use("https://example.com", scanned: false, slot))
        #expect(scan.problem != nil)
        #expect(slot.form === scan)
    }

    @Test func aSnippetAndItsCategoryAreSaved() throws {
        let category = CategoryForm(model.snippets, .new(parent: nil))
        category.save { Issue.record("saved without a name") }
        category.name = "Docker"
        category.save {}
        let docker = try #require(model.snippets.categories.first)
        let form = SnippetForm(model.snippets, .new(category: docker.id))
        #expect(!form.changed)
        form.name = "ps"
        #expect(!form.checks.pass())
        #expect(form.checks.wanted == .command)
        form.command = "docker ps"
        form.save {}
        let saved = try #require(model.snippets.snippets.first)
        #expect(saved.category == docker.id)
        // Taken out of its category, it is in none.
        let edit = SnippetForm(model.snippets, .edit(saved))
        edit.category = nil
        #expect(edit.changed)
        edit.save {}
        #expect(model.snippets.snippets.first?.category == nil)
    }
}
