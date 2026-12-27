import Foundation
import IOKit.ps
import IOKit.pwr_mgt
import JigScreenCore

/// Holds off the Mac's idle sleep while agents work. The display still sleeps: that stays the lock.
/// `pmset -g assertions` lists the hold by its name.
final class KeepAwake {
    static let name = "Jig Screen: agents at work"
    private var assertion: IOPMAssertionID?

    var isHolding: Bool { assertion != nil }

    /// Holds or lets go. A second call with the same answer changes nothing.
    func hold(_ on: Bool) {
        if on, assertion == nil {
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                                                     IOPMAssertionLevel(kIOPMAssertionLevelOn), KeepAwake.name as CFString, &id)
            if result == kIOReturnSuccess { assertion = id }
            NSLog("Jig Screen keeps the Mac awake: \(result == kIOReturnSuccess ? "on" : "failed (\(result))")")
        } else if !on, let id = assertion {
            IOPMAssertionRelease(id)
            assertion = nil
            NSLog("Jig Screen keeps the Mac awake: off")
        }
    }

    deinit { hold(false) }

    /// The Mac's own battery. Nil: a Mac with no battery, or none that can be read.
    static func battery() -> Battery? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = description[kIOPSCurrentCapacityKey] as? Int,
                  let max = description[kIOPSMaxCapacityKey] as? Int, max > 0 else { continue }
            let onBattery = description[kIOPSPowerSourceStateKey] as? String == kIOPSBatteryPowerValue
            return Battery(percent: Int((Double(current) * 100 / Double(max)).rounded()), onBattery: onBattery)
        }
        return nil
    }
}
