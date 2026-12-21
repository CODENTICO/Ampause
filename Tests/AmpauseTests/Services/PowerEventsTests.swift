import AppKit
import Testing

@testable import Ampause

@MainActor @Test func settingsOnlyPollFrequentlyForLiveReadings() {
    let navigation = SettingsNavigation()
    var pages: [SettingsPage] = []
    navigation.onPageChange = { [weak navigation] in
        if let page = navigation?.page { pages.append(page) }
    }
    for page in SettingsPage.allCases {
        navigation.select(page)
        #expect(page.showsReadings == [.menuBar, .battery, .energy].contains(page))
    }
    #expect(pages == Array(SettingsPage.allCases.dropFirst()))
    navigation.back()
    navigation.forward()
    #expect(pages.suffix(2) == [.history, .about])
}

@MainActor @Test func pollingChangesDoNotDuplicateWakeEventsOrRestartAfterStop() {
    let events = PowerEvents()
    let center = NSWorkspace.shared.notificationCenter
    var wakes = 0
    events.start(live: false) { if $0 { wakes += 1 } }
    defer { events.stop() }
    for live in [false, true, true, false] {
        events.schedule(live: live)
        #expect(events.pollingInterval == .seconds(live ? 4 : 60))
    }
    center.post(name: NSWorkspace.didWakeNotification, object: nil)
    #expect(wakes == 1)
    events.stop()
    events.schedule(live: true)
    center.post(name: NSWorkspace.didWakeNotification, object: nil)
    #expect(events.pollingInterval == nil && wakes == 1)
}
