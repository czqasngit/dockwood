import Foundation
import IOKit.ps

enum Power {
    static var onBattery: Bool {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        return IOPSGetProvidingPowerSourceType(info).takeUnretainedValue() as String == kIOPMBatteryPowerKey
    }
}
