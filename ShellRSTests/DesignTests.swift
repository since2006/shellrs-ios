import ShellRSCore
import SwiftUI
import Testing
import UIKit

@testable import ShellRS

/// The design's own pieces: its font, its icons, where its menus go, and how
/// a host's details say its login and its route.
@MainActor
struct DesignTests {
    @Test func theFontIsInTheApp() {
        for name in MonoFont.names {
            #expect(UIFont(name: name, size: 12) != nil, "\(name)")
        }
    }

    @Test func everyIconIsRead() {
        for (name, icon) in Lucide.all {
            #expect(!icon.path.isEmpty, "\(name)")
            let grid = CGRect(x: 0, y: 0, width: 24, height: 24).insetBy(dx: -0.01, dy: -0.01)
            let box = icon.path.cgPath.boundingBoxOfPath
            #expect(grid.contains(box), "\(name): \(box)")
        }
    }

    @Test func aMenuStaysInSight() {
        let room = CGSize(width: 400, height: 800)
        let size = CGSize(width: 240, height: 200)
        func corner(_ place: Floating.Place) -> CGPoint {
            MenuPlace.corner(of: size, at: place, from: CGPoint(x: 0, y: 50), in: room)
        }
        // Down and to the right of the finger, where the window starts at 50.
        #expect(corner(.at(CGPoint(x: 100, y: 150))) == CGPoint(x: 100, y: 100))
        // Up from it near the bottom, and no further right than there is room.
        #expect(corner(.at(CGPoint(x: 390, y: 800))) == CGPoint(x: 152, y: 550))
        // Under a button, their ends in line.
        let button = CGRect(x: 340, y: 60, width: 44, height: 44)
        #expect(corner(.under(button)) == CGPoint(x: 144, y: 58))
    }

    @Test func aHostsLoginAndRouteInALine() {
        #expect(HostFacts.auth(.credential(id: 1)) { _ in "deploy" }.hasSuffix(" · deploy"))
        // One deleted.
        #expect(!HostFacts.auth(.credential(id: 1)) { _ in nil }.contains("·"))
        let names: [UInt64: String] = [1: "edge", 2: "inner"]
        #expect(HostFacts.route(.jump(hosts: [1, 2])) { names[$0] }.hasSuffix(" · edge → inner"))
        #expect(HostFacts.route(.jump(hosts: [1, nil])) { names[$0] }.contains("edge → "))
        #expect(HostFacts.route(.proxyCommand(command: "nc %h %p")) { _ in nil }.hasSuffix(" · nc %h %p"))
    }
}
