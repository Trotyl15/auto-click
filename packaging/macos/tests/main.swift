import Foundation

var accessibility = true
var preflight = true
var probeGranted = true
var probes = 0
var accessibilityRequests = 0
let checks = PermissionChecks(
    accessibilityStatus: { accessibility },
    screenRecordingStatus: { preflight },
    probeScreenRecording: { done in probes += 1; done(probeGranted) },
    requestAccessibility: { accessibilityRequests += 1 }
)

// Already granted: no probe or repeated request.
checks.check { state in
    precondition(state.ready)
    checks.requestAccessibilityIfNeeded(state)
}
precondition(probes == 0 && accessibilityRequests == 0)

// A stale preflight result must not block working screen access.
preflight = false
checks.check { precondition($0.ready) }
precondition(probes == 1)

// Missing Accessibility must not also be described as missing Screen Recording.
accessibility = false
checks.check { state in
    precondition(state.missingNames == "Accessibility")
    checks.requestAccessibilityIfNeeded(state)
    checks.requestAccessibilityIfNeeded(state)
}
precondition(accessibilityRequests == 1)

// A denied screen query is not retried on every Start; manual retry is allowed.
accessibility = true
probeGranted = false
checks.check { precondition($0.missingNames == "Screen Recording") }
let deniedProbes = probes
checks.check { precondition(!$0.ready) }
precondition(probes == deniedProbes)
probeGranted = true
checks.check(retryScreenRecording: true) { precondition($0.ready) }
precondition(probes == deniedProbes + 1)

// A new grant reflected in preflight is picked up even after a denied probe.
probeGranted = false
checks.check { precondition(!$0.ready) }
let previousProbes = probes
preflight = true
checks.check { precondition($0.ready) }
precondition(probes == previousProbes)
print("Permission regression checks passed")
