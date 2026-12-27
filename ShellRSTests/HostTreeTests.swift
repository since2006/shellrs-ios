import ShellRSCore
import Testing

@testable import ShellRS

/// The tree as the desktop builds it.
struct HostTreeTests {
    let groups = [
        group(1, "生产"),
        group(2, "数据库", parent: 1),
        group(3, "测试"),
    ]
    let hosts = [
        host(1, "web", group: 1),
        host(2, "db", group: 2, address: "10.0.0.2"),
        host(3, "laptop"),
        host(4, "ci", group: 3, user: "deploy"),
    ]

    @Test func subgroupsComeFirstThenHosts() {
        let tree = HostTree(groups: groups, hosts: hosts)
        #expect(
            outline(tree) == [
                "生产", "  数据库", "    db", "  web",
                "测试", "  ci",
                "laptop",
            ])
    }

    @Test func aQueryKeepsWhatItFindsAndTheGroupsAboveIt() {
        // A host deep in the tree, by name, address or user, ignoring case.
        #expect(outline(HostTree(groups: groups, hosts: hosts, query: " DB ")) == ["生产", "  数据库", "    db"])
        #expect(outline(HostTree(groups: groups, hosts: hosts, query: "10.0.0.2")) == ["生产", "  数据库", "    db"])
        #expect(outline(HostTree(groups: groups, hosts: hosts, query: "deploy")) == ["测试", "  ci"])
        // A group, with all that is in it.
        #expect(outline(HostTree(groups: groups, hosts: hosts, query: "生产")) == ["生产", "  数据库", "    db", "  web"])
        // Only a host at the top: no group stays.
        #expect(outline(HostTree(groups: groups, hosts: hosts, query: "lap")) == ["laptop"])
        #expect(HostTree(groups: groups, hosts: hosts, query: "nothing").isEmpty)
    }

    @Test func aDragLandsBeforeTheRowDroppedOnOrAfterTheLast() {
        let siblings: [TreeNode] = [.host(id: 1), .host(id: 2), .host(id: 3)]
        // Dropped where it was.
        #expect(HostTree.drop(moving: 0, to: 0, among: siblings) == nil)
        #expect(HostTree.drop(moving: 0, to: 1, among: siblings) == nil)
        #expect(HostTree.drop(moving: 2, to: 3, among: siblings) == nil)
        #expect(HostTree.drop(moving: 0, to: 2, among: siblings) == .before(node: .host(id: 3)))
        #expect(HostTree.drop(moving: 2, to: 0, among: siblings) == .before(node: .host(id: 1)))
        #expect(HostTree.drop(moving: 0, to: 3, among: siblings) == .after(node: .host(id: 3)))
    }

    @Test func aGroupCountsTheHostsAtAnyDepth() {
        let tree = HostTree(groups: groups, hosts: hosts)
        #expect(tree.count == 4)
        #expect(tree.branches.map(\.tree.count) == [2, 1])
    }

    /// As the choice of 状态's hosts lists them.
    @Test func theSectionsNameEachGroupByItsPath() {
        let sections = HostTree(groups: groups, hosts: hosts).sections
        #expect(sections.map(\.path) == ["生产 / 数据库", "生产", "测试", nil])
        #expect(sections.map { $0.hosts.map(\.name) } == [["db"], ["web"], ["ci"], ["laptop"]])
        #expect(HostTree(groups: groups, hosts: hosts, query: "10.0.0.2").sections.map(\.path) == ["生产 / 数据库"])
        #expect(HostTree(groups: groups, hosts: hosts, query: "nothing").sections.isEmpty)
    }

    @Test func aRowTooDeepToGoFurtherInNamesTheGroupItIsIn() {
        let deep = (1...6).map { group(UInt64($0), "g\($0)", parent: $0 == 1 ? nil : UInt64($0 - 1)) }
        let tree = HostTree(groups: deep, hosts: [host(1, "web", group: 6)])
        func names(_ rows: [TreeRow]) -> [String] {
            rows.map {
                switch $0 {
                case .group(_, let name, _, _, _): name
                case .host(let host, _): host.name
                }
            }
        }
        #expect(
            names(TreeRow.rows(of: tree) { _ in true })
                == ["g1", "g2", "g3", "g4", "g4 / g5", "g5 / g6", "web"])
        // A group folded has none under it.
        #expect(names(TreeRow.rows(of: tree) { $0.id == 1 }) == ["g1", "g2"])
    }

    /// Dragged through the whole list, a row still only changes places with
    /// its siblings.
    @Test func aRowDroppedAnywhereLandsAmongItsSiblings() {
        // 生产, 数据库, db, web, 测试, ci, laptop
        let rows = TreeRow.rows(of: HostTree(groups: groups, hosts: hosts)) { _ in true }
        // 测试 to the top, and into 生产: before it, and after it.
        #expect(TreeRow.drop(moving: 4, to: 0, in: rows) == .before(node: .group(id: 1)))
        #expect(TreeRow.drop(moving: 4, to: 2, in: rows) == nil)
        // 生产 under all that is in 测试.
        #expect(TreeRow.drop(moving: 0, to: 6, in: rows) == .after(node: .group(id: 3)))
        // A host with no siblings goes nowhere.
        #expect(TreeRow.drop(moving: 6, to: 0, in: rows) == nil)
        #expect(TreeRow.drop(moving: 2, to: 5, in: rows) == nil)
    }

    @Test func groupPickersListPathsAndLeaveAGroupOutOfItself() {
        #expect(HostTree.groupOptions(groups).map(\.path) == ["生产", "生产 / 数据库", "测试"])
        #expect(HostTree.groupOptions(groups, excluding: 1).map(\.path) == ["测试"])
    }
}

/// The tree as text, a level indented two spaces.
private func outline(_ tree: HostTree, depth: Int = 0) -> [String] {
    let indent = String(repeating: "  ", count: depth)
    return tree.branches.flatMap { [indent + $0.group.name] + outline($0.tree, depth: depth + 1) }
        + tree.hosts.map { indent + $0.name }
}

private func group(_ id: UInt64, _ name: String, parent: UInt64? = nil) -> HostGroup {
    HostGroup(id: id, name: name, parent: parent, expanded: false)
}

private func host(
    _ id: UInt64, _ name: String, group: UInt64? = nil, address: String = "10.0.0.1",
    user: String = "root"
) -> Host {
    Host(
        id: id, publicId: "host-\(id)", name: name, protocol: .ssh, address: address, port: 22,
        user: user, auth: .password, route: .direct, group: group, notes: "", os: nil,
        markColor: 0)
}
