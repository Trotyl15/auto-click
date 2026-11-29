import Foundation

struct PermissionState: Equatable {
    let accessibility: Bool
    let screenRecording: Bool

    var ready: Bool { accessibility && screenRecording }

    var missingNames: String {
        var names: [String] = []
        if !accessibility { names.append("Accessibility") }
        if !screenRecording { names.append("Screen Recording") }
        return names.joined(separator: " and ")
    }
}

final class PermissionChecks {
    private let accessibilityStatus: () -> Bool
    private let screenRecordingStatus: () -> Bool
    private let probeScreenRecording: (@escaping (Bool) -> Void) -> Void
    private let requestAccessibility: () -> Void
    private var screenProbeDenied = false
    private var accessibilityRequested = false

    init(accessibilityStatus: @escaping () -> Bool,
         screenRecordingStatus: @escaping () -> Bool,
         probeScreenRecording: @escaping (@escaping (Bool) -> Void) -> Void,
         requestAccessibility: @escaping () -> Void) {
        self.accessibilityStatus = accessibilityStatus
        self.screenRecordingStatus = screenRecordingStatus
        self.probeScreenRecording = probeScreenRecording
        self.requestAccessibility = requestAccessibility
    }

    func check(retryScreenRecording: Bool = false, completion: @escaping (PermissionState) -> Void) {
        if screenRecordingStatus() {
            completion(PermissionState(accessibility: accessibilityStatus(), screenRecording: true))
        } else if screenProbeDenied && !retryScreenRecording {
            completion(PermissionState(accessibility: accessibilityStatus(), screenRecording: false))
        } else {
            // A real ScreenCaptureKit query can succeed when preflight is stale.
            // Do not keep retrying a denied query on every Start click.
            probeScreenRecording { [self] granted in
                screenProbeDenied = !granted
                completion(PermissionState(accessibility: accessibilityStatus(), screenRecording: granted))
            }
        }
    }

    func requestAccessibilityIfNeeded(_ state: PermissionState) {
        guard !state.accessibility, !accessibilityRequested else { return }
        accessibilityRequested = true
        requestAccessibility()
    }
}
