import Testing

@testable import SpotterCore

private func run(_ start: AppModel, _ events: [AppEvent]) -> (AppModel, [[AppEffect]]) {
    var m = start
    var all: [[AppEffect]] = []
    for e in events {
        let (n, fx) = AppStateMachine.reduce(m, e)
        m = n
        all.append(fx)
    }
    return (m, all)
}

@Suite struct AppStateMachineTests {
    @Test func startWithoutPermissionShowsGuideAndNeverCaptures() {
        let (m, fx) = run(AppModel(permissionOK: false), [.startRequested, .consentGiven])
        #expect(fx[0] == [.showPermissionGuide])
        #expect(fx[1].isEmpty)  // consent without a consent prompt does nothing
        #expect(!m.isCapturing)
        #expect(m.icon == .attention)
    }

    @Test func happyPathRequiresConsentEveryTime() {
        var (m, fx) = run(AppModel(permissionOK: true), [.startRequested])
        #expect(fx[0] == [.showConsent])
        #expect(!m.isCapturing)  // not capturing until consent
        (m, fx) = run(m, [.consentGiven])
        #expect(m.isCapturing && m.icon == .recording && fx[0] == [.startCapture])
        (m, fx) = run(m, [.stopRequested, .reviewFinished])
        #expect(!m.isCapturing && m.phase == .ready)
        // second session asks for consent again
        (m, fx) = run(m, [.startRequested])
        #expect(fx[0] == [.showConsent])
    }

    @Test func decliningConsentReturnsToReady() {
        let (m, _) = run(AppModel(permissionOK: true), [.startRequested, .consentDeclined])
        #expect(m.phase == .ready && !m.isCapturing)
    }

    @Test func revokedMidSessionStopsCaptureAndWarns() {
        let (m, fx) = run(
            AppModel(permissionOK: true), [.startRequested, .consentGiven, .permissionChanged(false)])
        #expect(fx[2].contains(.stopCapture(revoked: true)))
        #expect(fx[2].contains(.showReview))
        #expect(!m.isCapturing)
        #expect(m.warning != nil && m.permissionOK == false)
    }

    @Test func permissionGrantedLiveMovesToReady() {
        let (m, _) = run(AppModel(permissionOK: false), [.permissionChanged(true)])
        #expect(m.phase == .ready && m.icon == .idle)
    }

    @Test func recordingIconIffCapturing() {
        let events: [AppEvent] = [
            .startRequested, .consentGiven, .permissionChanged(true), .stopRequested, .captureStopped,
            .reviewFinished,
            .startRequested, .consentDeclined, .permissionChanged(false), .permissionChanged(true),
            .startRequested,
            .consentGiven, .quitRequested,
        ]
        var m = AppModel(permissionOK: true)
        for e in events {
            m = AppStateMachine.reduce(m, e).0
            #expect((m.icon == .recording) == m.isCapturing)
        }
    }

    @Test func quitWhileCapturingAsksFirst() {
        var (m, _) = run(AppModel(permissionOK: true), [.startRequested, .consentGiven])
        let fx = AppStateMachine.reduce(m, .quitRequested).1
        #expect(fx == [.confirmQuitWhileCapturing])
        m = AppModel(permissionOK: true)
        #expect(AppStateMachine.reduce(m, .quitRequested).1 == [.quit])
    }

    @Test func menuAvailability() {
        var (m, _) = run(AppModel(permissionOK: true), [])
        #expect(m.canStart && !m.canStop)
        (m, _) = run(m, [.startRequested, .consentGiven])
        #expect(!m.canStart && m.canStop)
    }
}

@Suite struct PermissionGuideTests {
    @Test func inputMonitoringIsRequiredAndAccessibilityIsNot() {
        let items = PermissionGuide.items(inputMonitoring: false, accessibility: true)
        let im = items.first { $0.id == "input-monitoring" }
        #expect(im?.required == true && im?.granted == false)
        #expect(items.first { $0.id == "accessibility" }?.required == false)
        #expect(im?.settingsURL.contains("Privacy_ListenEvent") == true)
        #expect(!PermissionGuide.canCapture(inputMonitoring: false))
    }
}
