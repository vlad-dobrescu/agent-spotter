import Foundation

/// Menu-bar app state as a pure state machine. The icon and menu are functions of this state, so the
/// "capturing" indicator cannot drift from whether capture is actually running.
public struct AppModel: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case needsPermission, ready, awaitingConsent, capturing, reviewing
    }

    public enum Icon: Equatable, Sendable { case idle, attention, recording, warning }

    public var phase: Phase
    public var permissionOK: Bool
    /// A message the user should see (permission revoked, capture failed). Cleared when acknowledged.
    public var warning: String?

    public init(permissionOK: Bool) {
        self.permissionOK = permissionOK
        self.phase = permissionOK ? .ready : .needsPermission
    }

    public var isCapturing: Bool { phase == .capturing }

    public var icon: Icon {
        if phase == .capturing { return .recording }
        if warning != nil { return .warning }
        if phase == .needsPermission { return .attention }
        return .idle
    }

    public var canStart: Bool { phase == .ready }
    public var canStop: Bool { phase == .capturing }
}

public enum AppEvent: Equatable, Sendable {
    case permissionChanged(Bool)
    case startRequested
    case consentGiven
    case consentDeclined
    case stopRequested
    case captureStopped
    case captureFailed(String)
    case reviewFinished
    case warningAcknowledged
    case quitRequested
}

public enum AppEffect: Equatable, Sendable {
    case showPermissionGuide
    case showConsent
    case startCapture
    case stopCapture(revoked: Bool)
    case showReview
    case showWarning(String)
    case confirmQuitWhileCapturing
    case quit
}

public enum AppStateMachine {
    public static func reduce(_ m: AppModel, _ e: AppEvent) -> (AppModel, [AppEffect]) {
        var m = m
        switch e {
        case .permissionChanged(let ok):
            m.permissionOK = ok
            switch m.phase {
            case .capturing where !ok:
                // Permission revoked mid-session: stop, keep what was captured, say so.
                m.phase = .reviewing
                m.warning =
                    "Input Monitoring was turned off, so capture stopped. Events after that point were not observed."
                return (m, [.stopCapture(revoked: true), .showWarning(m.warning!), .showReview])
            case .needsPermission where ok: m.phase = .ready
            case .ready where !ok: m.phase = .needsPermission
            case .awaitingConsent where !ok: m.phase = .needsPermission
            default: break
            }
            return (m, [])
        case .startRequested:
            guard m.phase == .ready || m.phase == .needsPermission else { return (m, []) }
            if !m.permissionOK {
                m.phase = .needsPermission
                return (m, [.showPermissionGuide])
            }
            m.phase = .awaitingConsent
            return (m, [.showConsent])
        case .consentGiven:
            guard m.phase == .awaitingConsent else { return (m, []) }
            m.phase = .capturing
            return (m, [.startCapture])
        case .consentDeclined:
            if m.phase == .awaitingConsent { m.phase = m.permissionOK ? .ready : .needsPermission }
            return (m, [])
        case .stopRequested:
            guard m.phase == .capturing else { return (m, []) }
            m.phase = .reviewing
            return (m, [.stopCapture(revoked: false), .showReview])
        case .captureStopped:
            return (m, [])
        case .captureFailed(let msg):
            m.phase = m.permissionOK ? .ready : .needsPermission
            m.warning = msg
            return (m, [.showWarning(msg)])
        case .reviewFinished:
            if m.phase == .reviewing { m.phase = m.permissionOK ? .ready : .needsPermission }
            return (m, [])
        case .warningAcknowledged:
            m.warning = nil
            return (m, [])
        case .quitRequested:
            return m.phase == .capturing ? (m, [.confirmQuitWhileCapturing]) : (m, [.quit])
        }
    }
}
