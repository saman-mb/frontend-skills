import XCTest
import SimDriver

final class SimDriverTests: XCTestCase {
    func testParseTap() throws {
        XCTAssertEqual(try Command.parse(["tap", "0", "1"]), .tap(nx: 0, ny: 1, udid: nil))
    }

    func testParseTapID() throws {
        XCTAssertEqual(
            try Command.parse(["tap-id", "Today", "--udid", "ABC"]),
            .tapID(query: "Today", udid: "ABC")
        )
    }

    func testParseTypeWithID() throws {
        XCTAssertEqual(
            try Command.parse(["type", "hi", "--id", "email"]),
            .type(text: "hi", element: "email", udid: nil)
        )
    }

    func testRejectOutOfRangeCoordinate() {
        XCTAssertThrowsError(try Command.parse(["tap", "1.2", "0.5"])) { error in
            XCTAssertTrue(String(describing: error).contains("1.2"))
        }
    }

    func testRejectUnknownKey() {
        XCTAssertThrowsError(try Command.parse(["key", "shift"]))
    }

    func testTypeRoundTripsUnicode() throws {
        XCTAssertEqual(
            try Command.parse(["type", "café 🍎"]),
            .type(text: "café 🍎", element: nil, udid: nil)
        )
    }

    func testEmptyTypeThrows() {
        XCTAssertThrowsError(try Command.parse(["type", ""])) { error in
            XCTAssertTrue(String(describing: error).contains("empty"))
        }
    }

    func testTapEncodesGuestRequest() throws {
        let command = try Command.parse(["tap", "0.25", "0.5"])
        XCTAssertEqual(guestRequest(for: command), Request(op: "tap", nx: 0.25, ny: 0.5))
    }

    func testSingleBootedIsDefault() throws {
        let listed = [
            SimDevice(udid: "A", name: "Off", booted: false),
            SimDevice(udid: "B", name: "On", booted: true),
        ]
        XCTAssertEqual(try resolveDevice(listed, udid: nil).udid, "B")
    }

    func testNoneBootedThrows() {
        let listed = [SimDevice(udid: "A", name: "Off", booted: false)]
        XCTAssertThrowsError(try resolveDevice(listed, udid: nil))
    }

    func testTwoBootedWithoutUDIDThrowsAndNamesBoth() {
        let listed = [
            SimDevice(udid: "A", name: "iPhone One", booted: true),
            SimDevice(udid: "B", name: "iPhone Two", booted: true),
        ]
        XCTAssertThrowsError(try resolveDevice(listed, udid: nil)) { error in
            let text = String(describing: error)
            XCTAssertTrue(text.contains("iPhone One"))
            XCTAssertTrue(text.contains("iPhone Two"))
            XCTAssertTrue(text.contains("--udid"))
        }
    }

    func testExplicitUDIDWins() throws {
        let listed = [
            SimDevice(udid: "A", name: "iPhone One", booted: true),
            SimDevice(udid: "B", name: "iPhone Two", booted: true),
        ]
        XCTAssertEqual(try resolveDevice(listed, udid: "B").name, "iPhone Two")
    }

    func testIdentifierWinsOverLabel() throws {
        let elements = [
            element(id: "other", label: "Today"),
            element(id: "Today", label: "Nope"),
        ]
        XCTAssertEqual(try match(query: "Today", in: elements).identifier, "Today")
    }

    func testAmbiguousTodayDoesNotPick() {
        let elements = [
            element(id: "a", label: "Today"),
            element(id: "b", label: "Today"),
        ]
        XCTAssertThrowsError(try match(query: "Today", in: elements)) { error in
            guard let matchError = error as? MatchError, case let .ambiguous(found) = matchError else {
                return XCTFail("expected ambiguous, got \(error)")
            }
            XCTAssertEqual(found.count, 2)
            let text = describe(matchError: matchError, query: "Today")
            XCTAssertTrue(text.contains("ambiguous match for Today"))
            XCTAssertTrue(text.contains("id=a"))
            XCTAssertTrue(text.contains("id=b"))
        }
    }

    func testUnknownQueryThrows() {
        XCTAssertThrowsError(try match(query: "Missing", in: [element(id: "a", label: "Today")])) { error in
            XCTAssertEqual(error as? MatchError, MatchError.none)
        }
    }

    func testDeadPortRestartsOnce() throws {
        let paths = SessionPaths(root: tempRoot())
        var starts = 0
        let port = try ensureSession(paths: paths, udid: "U", probe: { _ in
            starts >= 2
        }, start: {
            starts += 1
            try writeSession(SessionRecord(port: 7, udid: "U"), paths: paths)
        })
        XCTAssertEqual(starts, 2)
        XCTAssertEqual(port, 7)
    }

    func testSecondFailureIncludesLogPath() {
        let paths = SessionPaths(root: tempRoot())
        XCTAssertThrowsError(try ensureSession(paths: paths, udid: "U", probe: { _ in
            false
        }, start: {
            try writeSession(SessionRecord(port: 1, udid: "U"), paths: paths)
        })) { error in
            XCTAssertTrue(String(describing: error).contains("session.log"))
        }
    }

    func testRestoreWhenStealerIsFront() {
        var current: String? = "com.apple.Safari"
        var focus = FocusGuard(current: { current })
        focus.note()
        current = "com.apple.dt.Devices"
        var activated: String?
        focus.restore { activated = $0 }
        XCTAssertEqual(activated, "com.apple.Safari")
    }

    func testDoesNotYankNonStealer() {
        var current: String? = "com.apple.Safari"
        var focus = FocusGuard(current: { current })
        focus.note()
        current = "com.apple.Terminal"
        focus.note()
        var activated: String?
        focus.restore { activated = $0 }
        XCTAssertNil(activated)
        XCTAssertEqual(focus.lastHuman, "com.apple.Terminal")
    }

    func testRestoreFollowsLatestHuman() {
        var current: String? = "com.apple.Safari"
        var focus = FocusGuard(current: { current })
        focus.note()
        current = "com.google.Chrome"
        focus.note()
        current = "com.apple.dt.Xcode"
        var activated: String?
        focus.restore { activated = $0 }
        XCTAssertEqual(activated, "com.google.Chrome")
    }

    func testParseDeviceListReadsBooted() throws {
        let json = """
        {"devices":{"runtimeA":[{"udid":"A","name":"One","state":"Shutdown"}],"runtimeB":[{"udid":"B","name":"Two","state":"Booted"}]}}
        """.data(using: .utf8)!
        let devices = try parseDeviceList(json: json)
        XCTAssertTrue(devices.contains(SimDevice(udid: "B", name: "Two", booted: true)))
        XCTAssertTrue(devices.contains(SimDevice(udid: "A", name: "One", booted: false)))
    }

    func testParseScreenSizePicksTallestPortrait() {
        let text = """
        Port:
        Default width: 720
        Default height: 480
        Port:
        Default width: 7680
        Default height: 4320
        Port:
        Default width: 1206
        Default height: 2622
        Port:
        Default width: 100
        Default height: 200
        """
        let size = parseScreenSize(text)
        XCTAssertEqual(size?.w, 1206)
        XCTAssertEqual(size?.h, 2622)
    }

    func testParseListAppsKeepsPathAfterGroupContainers() {
        let text = """
        {
            "com.example.App" =     {
                CFBundleIdentifier = "com.example.App";
                GroupContainers =         {
                    "group.example" = "file:///tmp/group";
                };
                Path = "/Users/saman/Library/Developer/CoreSimulator/Devices/AAA/data/Containers/Bundle/Application/BBB/App.app";
            };
            "com.saman.mobileskills.simdriver.host" =     {
                CFBundleIdentifier = "com.saman.mobileskills.simdriver.host";
                Path = "/tmp/SimDriverHost.app";
            };
        }
        """
        let apps = parseListApps(text)
        XCTAssertEqual(apps.count, 2)
        XCTAssertEqual(apps[0].bundle, "com.example.App")
        XCTAssertTrue(apps[0].path.hasSuffix("App.app"))
        XCTAssertEqual(apps[1].bundle, hostBundleID)
    }

    func testRunningUserBundlesSkipsHost() {
        let udid = "AAA"
        let appPath = "/Users/saman/Library/Developer/CoreSimulator/Devices/AAA/data/Containers/Bundle/Application/BBB/App.app"
        let apps = [
            InstalledApp(bundle: "com.example.App", path: appPath),
            InstalledApp(bundle: hostBundleID, path: "/tmp/SimDriverHost.app"),
            InstalledApp(bundle: "com.apple.springboard", path: "/RuntimeRoot/SpringBoard.app"),
        ]
        let ps = """
        6781 launchd_sim /Users/saman/Library/Developer/CoreSimulator/Devices/AAA/data/var/run/launchd_bootstrap.plist
        6784 /RuntimeRoot/SpringBoard.app/SpringBoard
        9000 \(appPath)/App
        9001 /tmp/SimDriverHost.app/SimDriverHost
        """
        XCTAssertEqual(runningUserBundles(ps: ps, udid: udid, apps: apps), ["com.example.App"])
    }

    func testParseXcodeVersion() {
        XCTAssertEqual(parseXcodeVersion("Xcode 27.2\nBuild version 27B52\n"), "27.2")
    }

    private func element(id: String, label: String) -> Element {
        Element(
            identifier: id, label: label, type: "Button",
            frame: Frame(x: 1, y: 2, w: 3, h: 4),
            nx: 0, ny: 0, nw: 0, nh: 0, hittable: true, enabled: true
        )
    }

    private func tempRoot() -> String {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try! FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url.path
    }
}
