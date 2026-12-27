import ShellRSCore

/// The host tree as the list shows it, built the desktop's way: each level
/// lists its subgroups first, then its hosts; hosts with no group sit at the
/// top beside the top-level groups.
struct HostTree: Equatable {
    struct Branch: Equatable, Identifiable {
        let group: Group
        let tree: HostTree

        var id: UInt64 { group.id }
    }

    private(set) var branches: [Branch] = []
    private(set) var hosts: [Host] = []

    var isEmpty: Bool {
        branches.isEmpty && hosts.isEmpty
    }

    /// The hosts in it, at any depth.
    var count: Int {
        hosts.count + branches.reduce(0) { $0 + $1.tree.count }
    }

    /// Hosts of one group, which `path` names: 「生产 / 数据库」, `nil` for
    /// those in none.
    struct Section: Equatable, Identifiable {
        let path: String?
        let hosts: [Host]

        var id: UInt64 { hosts[0].id }
    }

    /// The hosts by the group they are in, in the tree's order; those in none
    /// last.
    var sections: [Section] { sections(in: nil) }

    private func sections(in path: String?) -> [Section] {
        let under = branches.flatMap { branch in
            branch.tree.sections(in: path.map { "\($0) / \(branch.group.name)" } ?? branch.group.name)
        }
        return hosts.isEmpty ? under : under + [Section(path: path, hosts: hosts)]
    }

    /// The tree of `groups` and `hosts`, each in the store's order. A query
    /// keeps the hosts it matches and the groups it matches with all that is
    /// in them, and drops the groups left with neither.
    init(groups: [Group], hosts: [Host], query: String = "") {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        self.init(
            groups: groups, hosts: hosts, query: query, parent: nil,
            everything: query.isEmpty, depth: 0)
    }

    private init(
        groups: [Group], hosts: [Host], query: String, parent: UInt64?, everything: Bool,
        depth: Int
    ) {
        // Deeper than there are groups only with a cycle, which the core
        // never makes: stop rather than recurse forever.
        guard depth <= groups.count else {
            return
        }
        for group in groups where group.parent == parent {
            let matched = everything || group.name.lowercased().contains(query)
            let tree = HostTree(
                groups: groups, hosts: hosts, query: query, parent: group.id,
                everything: matched, depth: depth + 1)
            if matched || !tree.isEmpty {
                branches.append(Branch(group: group, tree: tree))
            }
        }
        self.hosts = hosts.filter { $0.group == parent && (everything || $0.matches(query)) }
    }

    /// Where a row dragged among its siblings lands: before the one it was
    /// dropped on, or after the last. `nil` when it stays where it was.
    static func drop(moving index: Int, to destination: Int, among siblings: [TreeNode])
        -> TreeDrop?
    {
        guard siblings.indices.contains(index), destination != index, destination != index + 1
        else {
            return nil
        }
        guard destination < siblings.count else {
            return .after(node: siblings[siblings.count - 1])
        }
        return .before(node: siblings[destination])
    }

    /// Groups depth first, each named by its path (`生产 / 数据库`), for the
    /// pickers. A group `excluded` is left out with everything in it: a group
    /// cannot go into itself.
    static func groupOptions(_ groups: [Group], excluding excluded: UInt64? = nil)
        -> [GroupOption]
    {
        var options: [GroupOption] = []
        func add(under parent: UInt64?, prefix: String, depth: Int) {
            guard depth <= groups.count else {
                return
            }
            for group in groups where group.parent == parent && group.id != excluded {
                let path = prefix.isEmpty ? group.name : "\(prefix) / \(group.name)"
                options.append(GroupOption(id: group.id, path: path))
                add(under: group.id, prefix: path, depth: depth + 1)
            }
        }
        add(under: nil, prefix: "", depth: 0)
        return options
    }
}

/// A row of the tree as the list lays it out: a group or a host, at its
/// depth.
enum TreeRow: Equatable, Identifiable {
    /// `name` has the group's own before it where the depth no longer shows
    /// whose it is; `count` is the hosts in it and in the groups in it.
    case group(Group, name: String, expanded: Bool, count: Int, depth: Int)
    case host(Host, depth: Int)

    /// Deeper than this, a row goes no further in.
    static let deepest = 3

    var id: TreeNode { node }

    var node: TreeNode {
        switch self {
        case .group(let group, _, _, _, _): .group(id: group.id)
        case .host(let host, _): .host(id: host.id)
        }
    }

    private func isSibling(of other: TreeRow) -> Bool {
        switch (self, other) {
        case (.group(let a, _, _, _, _), .group(let b, _, _, _, _)): a.parent == b.parent
        case (.host(let a, _), .host(let b, _)): a.group == b.group
        default: false
        }
    }

    /// The rows of `tree`, each group's own under it while it is open.
    static func rows(of tree: HostTree, open: (Group) -> Bool) -> [TreeRow] {
        rows(of: tree, open: open, depth: 0, above: nil)
    }

    private static func rows(
        of tree: HostTree, open: (Group) -> Bool, depth: Int, above: Group?
    ) -> [TreeRow] {
        var rows: [TreeRow] = []
        for branch in tree.branches {
            let group = branch.group
            let expanded = open(group)
            let name =
                if depth > deepest, let above { "\(above.name) / \(group.name)" } else { group.name }
            rows.append(
                .group(group, name: name, expanded: expanded, count: branch.tree.count, depth: depth))
            if expanded {
                rows += self.rows(of: branch.tree, open: open, depth: depth + 1, above: group)
            }
        }
        return rows + tree.hosts.map { .host($0, depth: depth) }
    }

    /// Where the row at `index` lands dropped before the one at
    /// `destination`: among its siblings, groups among groups and hosts
    /// among hosts, as the core keeps them, wherever in the list that is.
    /// `nil` when it stays where it was.
    static func drop(moving index: Int, to destination: Int, in rows: [TreeRow]) -> TreeDrop? {
        guard rows.indices.contains(index) else {
            return nil
        }
        let siblings = rows.indices.filter { rows[$0].isSibling(of: rows[index]) }
        return HostTree.drop(
            moving: siblings.firstIndex(of: index) ?? 0,
            to: siblings.filter { $0 < destination }.count,
            among: siblings.map { rows[$0].node })
    }
}

/// A group as a picker lists it.
struct GroupOption: Hashable, Identifiable {
    let id: UInt64
    let path: String
}

extension Host {
    /// Whether what was typed in the search field finds the host: in its
    /// name, address or user, ignoring case, as on the desktop.
    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        return query.isEmpty
            || [name, address, user].contains { $0.lowercased().contains(query) }
    }
}
