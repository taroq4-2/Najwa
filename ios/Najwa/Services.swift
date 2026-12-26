import ActivityKit
import AlarmKit
import AppIntents
import AVFoundation
import CoreLocation
import SwiftUI
import UserNotifications
import NajwaCore

// MARK: Notifications

enum NotificationScheduler {
    static let adhanCategory = "NAJWA_ADHAN", adhanQuietCategory = "NAJWA_ADHAN_QUIET", silenceCategory = "NAJWA_SILENCE_ONLY", hiddenSilenceCategory = "NAJWA_SILENCE_HIDDEN", prayerCategory = "NAJWA_PRAYER", wirdCategory = "NAJWA_WIRD", infoCategory = "NAJWA_INFO", checkCategory = "NAJWA_CHECK", ramadanCategory = "NAJWA_RAMADAN", ratibaCategory = "NAJWA_RATIBA"
    static let silenceAction = "NAJWA_SILENCE", prayedAction = "NAJWA_PRAYED", jamaahAction = "NAJWA_JAMAAH", afterAction = "NAJWA_AFTER"
    static let openAction = "NAJWA_OPEN", snoozeAction = "NAJWA_SNOOZE", ramadanAction = "NAJWA_RAMADAN_ON", ratibaAction = "NAJWA_RATIBA_DONE", remindAction = "NAJWA_REMIND"

    static func registerCategories() {
        func action(_ id: String, _ key: String, _ symbol: String, open: Bool = false) -> UNNotificationAction {
            UNNotificationAction(identifier: id, title: T(key), options: open ? [.foreground] : [], icon: UNNotificationActionIcon(systemImageName: symbol))
        }
        let prayed = action(prayedAction, "action_prayed", "checkmark"), jamaah = action(jamaahAction, "action_prayed_jamaah", "person.2")
        let silence = action(silenceAction, "notify.silence_action", "moon.fill", open: true)
        let remind = action(remindAction, "notify_remind10_ios", "clock.arrow.circlepath")
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: adhanCategory, actions: [prayed, silence, remind], intentIdentifiers: []),
            UNNotificationCategory(identifier: adhanQuietCategory, actions: [prayed, remind], intentIdentifiers: []),
            UNNotificationCategory(identifier: infoCategory, actions: [], intentIdentifiers: []),
            UNNotificationCategory(identifier: checkCategory, actions: [prayed], intentIdentifiers: []),
            UNNotificationCategory(identifier: silenceCategory, actions: [silence], intentIdentifiers: []),
            // With the details hidden: the button alone, without Najwa's card, which would show them.
            UNNotificationCategory(identifier: hiddenSilenceCategory, actions: [silence], intentIdentifiers: []),
            UNNotificationCategory(identifier: prayerCategory, actions: [prayed, jamaah, action(afterAction, "action_after_adhkar", "circle.dotted.circle", open: true)], intentIdentifiers: []),
            UNNotificationCategory(identifier: wirdCategory, actions: [action(openAction, "reminder_wird_open", "book", open: true), action(snoozeAction, "notify_snooze", "clock")], intentIdentifiers: []),
            UNNotificationCategory(identifier: ramadanCategory, actions: [action(ramadanAction, "ramadan_prompt_enable", "moon.stars", open: true)], intentIdentifiers: []),
            UNNotificationCategory(identifier: ratibaCategory, actions: [action(ratibaAction, "r20_mark_prayed", "checkmark")], intentIdentifiers: []),
        ])
    }
    static func allowed() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return s == .authorized || s == .provisional
    }
    /// iOS has not asked yet, so its question may still be shown.
    static func undecided() async -> Bool { await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined }
    /// Asks; once the person has refused, iOS asks no more and Najwa opens its own page in Settings.
    @MainActor static func request() async -> Bool {
        let center = UNUserNotificationCenter.current()
        if await center.notificationSettings().authorizationStatus == .denied {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { await UIApplication.shared.open(url) }
            return false
        }
        return (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// New alerts first (the same identifiers replace), then what is no longer wanted goes: never a moment without the next adhan.
    /// False when iOS did not take some of them, so the plan is tried again.
    @discardableResult static func reschedule(_ p: Preferences, now: Date = Date()) async -> Bool {
        let center = UNUserNotificationCenter.current()
        await MainActor.run { problem = "asking" }
        guard await allowed() else {
            center.removeAllPendingNotificationRequests()
            // No alert, no automation: nothing is expected of it.
            SettingsStore.defaults.removeObject(forKey: PrayerSilence.expectedKey)
            await MainActor.run { problem = "not allowed"; failed = false }
            return true
        }
        await MainActor.run { problem = "adding" }
        var refused = ""
        let state = WorshipFile.load(), today = WorshipDay.today(now, p), alarms = PrayerAlarms.adhans(), iqamaAlarms = PrayerAlarms.adhans("iqama")
        let list = upcomingAlerts(from: now, prefs: p).compactMap { a in content(a, p, state, today, alarms: alarms, iqamaAlarms: iqamaAlarms).map { (a, $0) } }
        let wanted = Set(list.map(\.0.id))
        func add(_ part: ArraySlice<(ScheduledAlert, UNMutableNotificationContent)>) async {
            for (alert, content) in part {
                if Task.isCancelled { return }
                // An absolute delay stays right when the phone's time zone differs from the city's.
                let delay = alert.at.timeIntervalSinceNow
                guard delay > 1 else { continue }
                do { try await center.add(UNNotificationRequest(identifier: alert.id, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false))) }
                catch { refused = String(describing: error) }
            }
        }
        // The nearest alerts are in place before anything old goes, and the old goes before iOS's limit of 64 is reached.
        await add(list.prefix(4))
        if Task.isCancelled { return true }
        // The portion is read: its put-off reminder goes too.
        let wirdDone = !p.wirdReminder || state.pagesToday(today) >= state.goal(today)
        let stale = await center.pendingNotificationRequests().map(\.identifier).filter { !wanted.contains($0) && (wirdDone || !$0.hasPrefix("snooze:")) && !$0.hasPrefix("test:") && !$0.hasPrefix("remind:") }
        center.removePendingNotificationRequests(withIdentifiers: stale)
        // Yesterday's calls have nothing left to say.
        let past = now.timeIntervalSince1970 - 12 * 3600
        let gone = await center.deliveredNotifications().map(\.request.identifier).filter { id in
            ["preAdhan:", "adhan:", "iqama:", "afterPrayer:", "logCheck:"].contains { id.hasPrefix($0) } && (id.split(separator: ":").last.flatMap { Double($0) } ?? now.timeIntervalSince1970) < past
        }
        if !gone.isEmpty { center.removeDeliveredNotifications(withIdentifiers: gone) }
        if wirdDone {
            let old = await center.deliveredNotifications().map(\.request.identifier).filter { $0.hasPrefix("wird:") || $0.hasPrefix("snooze:") }
            center.removeDeliveredNotifications(withIdentifiers: old)
        }
        await add(list.dropFirst(4))
        PrayerSilence.expect(list.filter { $0.0.kind == .adhan && p.silencePrayers.contains($0.0.event.prayer) }.map(\.0.at), now: now)
        let outcome = refused
        await MainActor.run { problem = outcome.isEmpty ? "\(list.count) planned" : outcome; failed = !outcome.isEmpty }
        return outcome.isEmpty
    }
    /// The last adhan iOS holds an alert for. Read from the alerts' own names: a trigger by interval counts anew from every question.
    static func plannedUntil() async -> Date? {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("adhan:") || $0.hasPrefix("iqama:") }
            .compactMap { $0.split(separator: ":").last.flatMap { Double($0) } }.max().map { Date(timeIntervalSince1970: $0) }
    }
    /// How the last planning went, for the tests.
    @MainActor static var problem = ""
    /// Why an alert went without its picture, for the tests.
    nonisolated(unsafe) static var artProblem = ""
    /// iOS says alerts are allowed yet did not take them: the settings page shows it, with a way to try again.
    @MainActor static var failed = false
    /// What was just recorded no longer needs its reminder.
    static func drop(_ ids: @escaping @Sendable (String) -> Bool) {
        let center = UNUserNotificationCenter.current()
        center.getPendingNotificationRequests { list in center.removePendingNotificationRequests(withIdentifiers: list.map(\.identifier).filter(ids)) }
        center.getDeliveredNotifications { list in center.removeDeliveredNotifications(withIdentifiers: list.map(\.request.identifier).filter(ids)) }
    }
    static func prayed(_ p: Prayer, _ day: CivilDate, _ prefs: Preferences) {
        guard let at = PrayerCalculator().calculate(day, prefs).time(p) else { return }
        let tail = ":\(p.rawValue):\(Int(at.timeIntervalSince1970))"
        drop { $0.hasSuffix(tail) && ["afterPrayer:", "logCheck:", "preAdhan:", "adhan:", "iqama:", "remind:"].contains(where: $0.hasPrefix) }
    }
    /// A sample alert in a few seconds.
    static func test(_ kind: AlertKind, _ p: Preferences) async -> Bool {
        guard await allowed(), let e = PrayerCalculator().around(Date(), p).flatMap(\.events).first(where: { $0.prayer.isPrayer && $0.time > Date() }),
              let c = content(ScheduledAlert(kind: kind, event: e, at: Date()), p, WorshipState(), WorshipDay.today(Date(), p), test: true) else { return false }
        // An automation that answers this sample silences for a moment, not for a real prayer.
        if kind == .adhan { let now = Date().timeIntervalSince1970; SettingsStore.defaults.set([now, now + 60], forKey: trialSilenceKey) }
        return (try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "test:\(kind.rawValue)", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)))) != nil
    }
    /// The whole moment in two minutes: the adhan in 30 seconds, the iqama a minute later, with the timer between them.
    /// It records nothing: a "Prayed" on these alerts is ignored.
    static func trial(_ p: Preferences) async -> Prayer? {
        guard await allowed(), let e = PrayerCalculator().around(Date(), p).flatMap(\.events).first(where: { $0.prayer.isPrayer && $0.time > Date() }) else { return nil }
        // A "Silence now" of a few minutes ago must not answer for the trial's adhan.
        PrayerSilence.forget()
        // The alerts say the trial's own times: the iqama a minute after the adhan, as it comes.
        var p = p
        p.iqamaMinutes[e.prayer] = 1; p.iqamaClock = [:]
        let now = Date(), adhan = PrayerEvent(prayer: e.prayer, time: now.addingTimeInterval(30)), center = UNUserNotificationCenter.current()
        // An automation that answers the trial's adhan silences for two minutes, not for a real prayer.
        SettingsStore.defaults.set([now.timeIntervalSince1970, now.addingTimeInterval(150).timeIntervalSince1970], forKey: trialSilenceKey)
        for (kind, delay) in [(AlertKind.adhan, 30.0), (.iqama, 90.0)] {
            guard let c = content(ScheduledAlert(kind: kind, event: adhan, at: now.addingTimeInterval(delay)), p, WorshipState(), WorshipDay.today(now, p), test: true) else { continue }
            try? await center.add(UNNotificationRequest(identifier: "test:trial-\(kind.rawValue)", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)))
        }
        return e.prayer
    }
    static let trialSilenceKey = "najwa.silence.trial"
    /// The adhan alert's own words, for an automation that runs when it arrives (iOS 27).
    static var adhanWords: String {
        words(T("alert_adhan_title_ios", "\u{1}"))
    }
    /// The longest part of the title beside the prayer's name: no other alert of Najwa may contain it.
    static func words(_ title: String) -> String {
        title.components(separatedBy: "\u{1}").map { $0.trimmingCharacters(in: .whitespaces) }.max { $0.count < $1.count } ?? ""
    }
    /// "In ten minutes", from the adhan or iqama alert. Its title is not the adhan's own: the silence's automation must not answer it.
    static func remind(_ p: Prayer, _ at: Date, _ prefs: Preferences) {
        let c = UNMutableNotificationContent(), name = prefs.prayerName(PrayerEvent(prayer: p, time: at))
        c.title = prefs.hideDetails ? T("system_brand") : T("notify_remind_title_ios", name)
        c.body = prefs.hideDetails ? T("system_private_alert") : T("next_prayer_detail")
        c.sound = .default; c.filterCriteria = "prayer"; c.categoryIdentifier = prefs.prayerLog && !prefs.hideDetails ? checkCategory : infoCategory
        c.userInfo = ["prayer": p.rawValue, "at": at.timeIntervalSince1970, "kind": "remind", "page": "home"]
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "remind:\(p.rawValue):\(Int(at.timeIntervalSince1970))", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 600, repeats: false)))
    }
    static func snooze(_ content: UNNotificationContent) {
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "snooze:" + UUID().uuidString, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3600, repeats: false)))
    }

    /// Letters per page, for the Quran's share of the day's harvest.
    static let harvestMushaf = Mushaf(lettersIn: Bundle.main.bundleURL.appendingPathComponent("quran"))
    static func content(_ a: ScheduledAlert, _ p: Preferences, _ state: WorshipState, _ today: CivilDate, alarms: Set<Int> = [], iqamaAlarms: Set<Int> = [], test: Bool = false) -> UNMutableNotificationContent? {
        let c = UNMutableNotificationContent()
        let q = a.event.prayer, day = WorshipDay.of(q, at: a.event.time, p)
        let prayer = p.prayerName(a.event), time = NajwaFormat.time(a.event.time, p), soonToday = day == today
        c.threadIdentifier = "najwa.\(a.kind.rawValue)"
        c.userInfo = ["prayer": q.rawValue, "at": a.event.time.timeIntervalSince1970, "until": a.event.time.addingTimeInterval(Double(p.silence(a.event)) * 60).timeIntervalSince1970]
        if let card = CardFacts(p, a.event).text { c.userInfo["card"] = card }
        c.sound = .default
        // A Focus with Najwa's filter lets prayers through and holds the rest.
        c.filterCriteria = a.kind.essential ? "prayer" : "reminder"
        c.userInfo["kind"] = a.kind.rawValue
        func page(_ v: String) { c.userInfo["page"] = v }
        page("home")
        // On a day of excuse no alert asks whether the prayer was prayed.
        let logs = p.prayerLog && !state.log.excusedNow(today)
        let around = PrayerCalculator().around(a.event.time, p).flatMap(\.events)
        // The main facts of the prayer, in every prayer alert.
        let moments = momentsLine(a.event.time, a.event.time.addingTimeInterval(TimeInterval(p.iqama(a.event) * 60)), p)
        let place = (p.mosque.map { T("home_mosque", $0.name) } ?? p.city.name) + " · " + NajwaFormat.hijri(a.event.time, zone: p.city.timeZone, offset: p.hijriOffset, digits: p.digits)
        let following = around.first { $0.prayer.isPrayer && $0.time > a.event.time.addingTimeInterval(60) }.map { T("alert_next_ios", p.prayerName($0), NajwaFormat.time($0.time, p)) + " · " } ?? ""
        switch a.kind {
        case .adhan:
            c.title = T("alert_adhan_title_ios", prayer)
            page("adhkar/adhan")
            c.subtitle = moments
            c.body = p.isJumuah(a.event) ? place : T("alert_iqama_left_ios", NajwaFormat.number(p.iqama(a.event), p)) + " · " + place
            c.relevanceScore = 1
            c.interruptionLevel = p.timeSensitive ? .timeSensitive : .active
            c.sound = AdhanFiles.notification(p.sound(q))
            let silent = p.silenceButton && p.silencePrayers.contains(q)
            // A system alarm that really is set calls this adhan: never two at once, and never none.
            if alarms.contains(Int(a.event.time.timeIntervalSince1970)) { c.sound = nil }
            // Muted for a while by the person: it arrives, without a sound.
            if !test, p.adhanMuted(a.at) { c.sound = nil }
            c.categoryIdentifier = logs ? (silent ? adhanCategory : adhanQuietCategory) : silent ? silenceCategory : infoCategory
        case .iqama:
            if !test, state.log.prayed(day, q) { return nil }
            c.title = T("notify.iqama_title %@", prayer)
            c.subtitle = moments
            c.body = following + place
            c.relevanceScore = 0.9
            c.sound = AdhanFiles.notification(p.iqamaSound) ?? (test ? .default : nil)
            if iqamaAlarms.contains(Int(a.event.time.timeIntervalSince1970)) || (!test && p.adhanMuted(a.at)) { c.sound = nil }
            c.interruptionLevel = .active
            c.categoryIdentifier = logs ? adhanQuietCategory : infoCategory
        case .friday:
            c.title = T("notify.friday_title")
            c.subtitle = T("notify.friday_body %@ %@", time, p.city.name)
            c.body = T("system_friday_detail") + " · " + NajwaFormat.hijri(a.event.time, zone: p.city.timeZone, offset: p.hijriOffset, digits: p.digits)
        case .preAdhan:
            c.title = T("notify_pre_title", prayer)
            c.subtitle = moments
            c.body = T("notify_pre_body", p.preAdhanMinutes, time) + " · " + place
            c.categoryIdentifier = infoCategory
        case .afterPrayer:
            if state.log.status(day, q) != nil || state.log.excusedNow(day) { return nil }
            c.title = T("after_prayer_title", prayer)
            c.body = T("after_prayer_text")
            c.sound = nil
            c.categoryIdentifier = prayerCategory
            page("adhkar/after")
        case .logCheck:
            if state.log.status(day, q) != nil || state.log.excusedNow(day) { return nil }
            c.title = T("log_check_title", prayer)
            c.body = T(q == .fajr ? "log_check_fajr_text" : "log_check_text", prayer)
            c.categoryIdentifier = checkCategory
            page("log")
        case .weekly:
            // The week that ends on the Friday it arrives; counted now only when that Friday is today.
            let w = WeekSummary.build(state, day)
            c.title = T("weekly_title")
            c.body = !soonToday ? T("weekly_open_ios") : T("weekly_text", NajwaFormat.number(w.prayed, p), NajwaFormat.number(state.log.expected(day, 7), p), T("quran_pages", NajwaFormat.number(w.pages, p)), NajwaFormat.number(w.adhkarDays, p), NajwaFormat.number(w.khatmaPercent, p))
            // The challenge's week on its own line: it is no worship to be counted with it.
            if soonToday, let quiz = quizWeekText(p, QuizStore.load(), CivilDate(a.at, in: p.city.timeZone)) { c.body += "\n" + quiz }
            page("log")
        case .ramadan:
            c.title = T("ramadan_prompt_title"); c.body = T("ramadan_prompt_text") + "\n" + T("ramadan_confirm_ios")
            c.categoryIdentifier = ramadanCategory
        case .renew:
            c.title = T("notify_renew_title"); c.body = T("notify_renew_body")
            c.sound = nil
        case .suhoor:
            // Before Fajr the day is still yesterday's: the excuse is asked of the day it is now.
            if state.log.excusedNow(today) { return nil }
            c.title = T("reminder_suhoor_title")
            c.subtitle = T("notify_fajr_at", NajwaFormat.time(a.event.time, p))
            c.body = T("reminder_suhoor_text", p.suhoorMinutes)
            // The first of Ramadan is reckoned: a country may begin a day later.
            if Hijri.isRamadan(day, p), Hijri.day(day, offset: p.hijriOffset) == 1 { c.body += "\n" + T("ramadan_confirm_ios") }
        case .shawwal:
            if state.log.excusedNow(today) { return nil }
            c.title = T("shawwal_title_ios"); c.body = T("shawwal_text_ios")
            page("log")
        case .taraweeh where state.log.excusedNow(today), .duha where state.log.excusedNow(today), .qiyam where state.log.excusedNow(today): return nil
        case .taraweeh: c.title = T("reminder_taraweeh_title"); c.body = T("reminder_taraweeh_text") + " · " + p.city.name
        case .sunrise: c.title = T("reminder_sunrise_title", p.sunriseLeadMinutes); c.body = T("notify_sunrise_at", time)
        case .duha: c.title = T("reminder_duha_title"); c.body = T("reminder_duha_text")
        case .qiyam: c.title = T("reminder_qiyam_title"); c.body = T("reminder_qiyam_text")
        case .dayHarvest:
            // The day, counted when it is today; a later day is counted when Najwa plans again.
            c.title = T("harvest_title")
            c.threadIdentifier = "najwa.harvest"
            c.sound = nil
            page("rawatib")
            // A day of excuse has no portion of prayers to count.
            if state.log.excusedNow(today) { return nil }
            guard soonToday else { c.body = T("harvest_open"); break }
            let s = DaySummary.build(state, p, now: a.at.addingTimeInterval(-60), mushaf: harvestMushaf)
            let rakahs = state.log.rawatibRakahs(day), houses = state.log.rawatibDays(day, 365)
            // Only what the person keeps in Najwa is counted.
            c.subtitle = [p.companion ? T("harvest_hasanat", NajwaFormat.number(s.hasanat, p)) : nil, p.prayerLog ? T("harvest_prayers", NajwaFormat.number(s.prayed, p)) : nil].compactMap { $0 }.joined(separator: " · ")
            let left = Set(Ratiba.allCases).subtracting(state.log.rawatibDone(day))
            // On Friday Dhuhr is not prayed, so its rawatib are not asked for: the count alone.
            let friday = p.jumuah && day.isoWeekday == 5 && left.allSatisfy { $0.prayer == .dhuhr }
            c.body = (rakahs < Ratiba.dayRakahs && friday ? T("r20_ring", rakahs, Ratiba.dayRakahs) : rakahs >= Ratiba.dayRakahs ? T("harvest_house") : left == [.ishaAfter] ? T("harvest_house_left") : rakahs > 0 ? T("harvest_house_rest", NajwaFormat.number(rakahs, p), NajwaFormat.number(Ratiba.dayRakahs, p)) : T("harvest_house_start"))
                + (houses > 0 ? "\n" + T("harvest_houses", NajwaFormat.number(houses, p)) : "")
        case .rawatibBefore, .rawatibAfter:
            // The sunnah before or after this prayer: nothing once it is marked, or on a day of excuse.
            guard let r = Ratiba.of(q, before: a.kind == .rawatibBefore) else { return nil }
            if state.log.excusedNow(today) || (soonToday && state.log.rawatibDone(day).contains(r)) { return nil }
            c.title = T(RatibaText.title(r, jumuah: p.isJumuah(a.event)))
            c.body = T(RatibaText.virtue(r)) + "\n" + T("r20_left_today", Ratiba.dayRakahs - (soonToday ? state.log.rawatibRakahs(day) : 0), Ratiba.dayRakahs)
            c.categoryIdentifier = ratibaCategory
            c.userInfo["ratiba"] = r.rawValue
            c.userInfo["day"] = day.description
            page("rawatib")
        case .morningAdhkar, .eveningAdhkar, .sleepAdhkar:
            let k: AdhkarCategory = a.kind == .morningAdhkar ? .morning : a.kind == .eveningAdhkar ? .evening : .sleep
            let left = state.left(k, day)
            if soonToday && left == 0 { return nil }
            // Already offered tonight, as the Sleep Focus began.
            if a.kind == .sleepAdhkar, SettingsStore.defaults.string(forKey: "najwa.sleep.offered") == day.description { return nil }
            c.title = T(a.kind == .morningAdhkar ? "reminder_morning_title" : a.kind == .eveningAdhkar ? "reminder_evening_title" : "sleep_adhkar_title")
            c.body = soonToday && left < Adhkar.items(k).count ? T("next_left", NajwaFormat.number(left, p)) : T("reminder_adhkar_text")
            page("adhkar/" + k.rawValue)
        case .kahf:
            if soonToday && Set(293...304).isSubset(of: state.readPages(day)) { return nil }
            let next = (293...304).first { !(soonToday && state.readPages(day).contains($0)) } ?? 293
            c.title = T("reminder_kahf_title"); c.body = T("reminder_kahf_text"); page("page/\(next)")
        case .zakat:
            c.title = T("z22_reminder_title")
            // The amount from the last calculation, so the alert says what to pay; prices change, so it says so too.
            let saved = ZakatStore.load(), sum = Zakat.of(saved), due = sum.due
            // Gold or silver left without a price would make the amount too small: then none is said.
            c.body = due > 0 && sum.missing == nil ? T("z22_reminder_amount", ZakatStore.money(due, saved.currency, p, up: true)) : T("z22_reminder_text")
            page("zakat")
        case .fitr:
            c.title = T("fitr_reminder_title_ios"); c.body = T("fitr_reminder_text_ios")
        case .memo:
            // Counted for the day it arrives; reviewed since, it has nothing to say.
            let due = state.memoDue(day).count
            if due == 0 { return nil }
            c.title = T("memo_title_ios"); c.body = T("memo_reminder_text_ios", NajwaFormat.number(due, p))
            page("memo")
        case .circle:
            let tasks = (TahfizFile.stored()?.students ?? []).reduce(0) { $0 + $1.due(day).count + ($1.wantsNew(day) ? 1 : 0) }
            if tasks == 0 { return nil }
            c.title = T("circle_reminder_title_ios"); c.body = T("circle_reminder_text_ios", NajwaFormat.number(tasks, p))
            page("hifz")
        case .fasting:
            if state.log.excusedNow(today) { return nil }
            c.title = T("reminder_fasting_title")
            c.body = fastingReason(day.adding(days: 1), p).map { T("fast_" + $0.rawValue) } ?? T("notify_fasting_body")
            // The date is reckoned, and no one fasts the days of Eid.
            c.body += "\n" + T("fast_confirm")
        case .quiz:
            guard QuizReminder.write(c, CivilDate(a.event.time, in: p.city.timeZone), p) else { return nil }
            c.categoryIdentifier = infoCategory
            page("quiz/daily")
        case .wird:
            let left = max(state.goal(today) - (soonToday ? state.pagesToday(day) : 0), 0)
            if soonToday && left == 0 { return nil }
            c.title = T("reminder_wird_title")
            let idle = (1...3).allSatisfy { state.pagesToday(today.adding(days: -$0)) == 0 }
            if idle { c.body = T("reminder_wird_gentle") } else {
                let f = DateFormatter()
                f.calendar = Calendar(identifier: .gregorian)
                f.timeZone = TimeZone(identifier: "UTC")
                f.setLocalizedDateFormatFromTemplate("dMMMM")
                c.body = T("reminder_wird_text", T("quran_pages", NajwaFormat.number(left, p)), f.string(from: state.finishDate(today).utcStart.addingTimeInterval(43_200)))
            }
            c.categoryIdentifier = wirdCategory
            page("page/\(min(state.quran.page + 1, Mushaf.pages))")
        }
        if p.hideDetails && a.kind != .renew {
            // The adhan keeps its words, without the prayer's name: an automation that silences the phone looks for them.
            let silent = a.kind == .adhan && p.silenceButton && p.silencePrayers.contains(q)
            c.title = a.kind == .adhan ? T("alert_adhan_title_ios", T("intent_prayer")) : T("system_brand")
            c.subtitle = ""; c.body = T("system_private_alert"); c.categoryIdentifier = silent ? hiddenSilenceCategory : ""
            return c
        }
        if p.alertPicture, [.adhan, .iqama, .preAdhan, .friday].contains(a.kind), let url = AlertArt.file(q, iqama: a.kind == .iqama, accent: p.accent) {
            do { c.attachments = [try UNNotificationAttachment(identifier: "art", url: url)] } catch { artProblem = String(describing: error); try? FileManager.default.removeItem(at: url) }
        }
        return c
    }
}

/// The adhan files a notification or an alarm may play.
enum AdhanFiles {
    static var custom: URL { URL.libraryDirectory.appending(path: "Sounds/najwa-custom.caf") }
    static var hasCustom: Bool { FileManager.default.fileExists(atPath: custom.path) }
    static func name(_ s: AdhanSound) -> String? {
        switch s { case .adhan1: "adhan1.caf"; case .adhan2: "adhan2.caf"; case .custom: hasCustom ? custom.lastPathComponent : "adhan2.caf"; case .system, .none: nil }
    }
    static func notification(_ s: AdhanSound) -> UNNotificationSound? {
        if s == .none { return nil }
        return name(s).map { UNNotificationSound(named: UNNotificationSoundName($0)) } ?? .default
    }
    enum Failure: Error { case tooBig, unreadable }
    /// Keeps the first 29 seconds of an audio file (iOS allows 30), fading out, in the form alerts can play.
    static func importFile(_ source: URL) throws {
        let scoped = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        if let size = try? source.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > 32 * 1024 * 1024 { throw Failure.tooBig }
        let file = try AVAudioFile(forReading: source)
        let from = file.processingFormat
        guard from.sampleRate > 0, file.length > 0, let to = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 22_050, channels: 1, interleaved: false), let converter = AVAudioConverter(from: from, to: to),
              let input = AVAudioPCMBuffer(pcmFormat: from, frameCapacity: AVAudioFrameCount(min(Double(file.length), 29 * from.sampleRate))) else { throw Failure.unreadable }
        try file.read(into: input, frameCount: input.frameCapacity)
        guard input.frameLength > 0, let output = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(input.frameLength) * 22_050 / from.sampleRate) + 4096) else { throw Failure.unreadable }
        var given = false
        var problem: NSError?
        converter.convert(to: output, error: &problem) { _, status in
            if given { status.pointee = .endOfStream; return nil }
            given = true
            status.pointee = .haveData
            return input
        }
        guard problem == nil, output.frameLength > 0, let p = output.floatChannelData?[0] else { throw Failure.unreadable }
        let n = Int(output.frameLength), fade = min(n, 22_050 * 2)
        for i in 0..<fade { p[n - 1 - i] *= Float(i) / Float(fade) }
        try FileManager.default.createDirectory(at: custom.deletingLastPathComponent(), withIntermediateDirectories: true)
        let temporary = custom.deletingLastPathComponent().appending(path: "new.caf")
        try? FileManager.default.removeItem(at: temporary)
        do {
            let target = try AVAudioFile(forWriting: temporary, settings: [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false],
                                         commonFormat: .pcmFormatFloat32, interleaved: false)
            try target.write(from: output)
        }
        try? FileManager.default.removeItem(at: custom)
        try FileManager.default.moveItem(at: temporary, to: custom)
    }
    /// A custom sound that did not come along (a backup opened on another phone) falls back to the app's own.
    static func heal(_ p: Preferences) -> Preferences {
        guard !hasCustom else { return p }
        var p = p
        p.customSoundName = ""
        if p.adhanSound == .custom { p.adhanSound = .adhan2 }
        if p.fajrSound == .custom { p.fajrSound = .adhan2 }
        if p.iqamaSound == .custom { p.iqamaSound = .none }
        p.soundFor = p.soundFor.filter { $0.value != .custom }
        return p
    }
    static func removeCustom() { try? FileManager.default.removeItem(at: custom) }
}

// MARK: System alarms

struct NajwaAlarmData: AlarmMetadata {
    var prayer: String
    var kind: TimerKind
}

/// The system alarm at the adhan or iqama: rings even in silent mode or a Focus, with its own Dynamic Island alert.
enum PrayerAlarms {
    private static let key = "najwa.alarms.v1"
    static var authorized: Bool { AlarmManager.shared.authorizationState == .authorized }

    /// The adhans a system alarm is set for, by their time.
    static func adhans(_ kind: String = "adhan") -> Set<Int> {
        guard authorized, let held = try? AlarmManager.shared.alarms else { return [] }
        let ids = Set(held.map { $0.id.uuidString }), stored = SettingsStore.defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        return Set(stored.filter { $0.key.hasPrefix(kind + ":") && ids.contains($0.value) }.compactMap { $0.key.split(separator: ":").dropFirst(2).first.flatMap { Int($0) } })
    }
    /// A prayer just recorded: its iqama alarm, if one waits, no longer rings.
    static func prayed(_ p: Prayer, _ day: CivilDate, _ prefs: Preferences) {
        guard let at = PrayerCalculator().calculate(day, prefs).time(p), let waiting = (try? AlarmManager.shared.alarms)?.filter({ $0.state == .scheduled }) else { return }
        let start = "iqama:\(p.rawValue):\(Int(at.timeIntervalSince1970)):", stored = SettingsStore.defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        let ids = Set(stored.filter { $0.key.hasPrefix(start) }.values)
        for a in waiting where ids.contains(a.id.uuidString) { try? AlarmManager.shared.cancel(id: a.id) }
    }
    private static func ringing(_ id: UUID) -> Bool { (try? AlarmManager.shared.alarms)?.contains { $0.id == id && $0.state == .alerting } ?? false }
    /// iOS did not take an alarm that was asked for: the settings page says so.
    @MainActor static var failed = false
    /// Why iOS last refused, for the tests.
    @MainActor static var refusal = ""
    static func request() async -> Bool {
        do {
            let state = try await AlarmManager.shared.requestAuthorization()
            if state != .authorized { await MainActor.run { refusal = "\(state)" } }
            return state == .authorized
        } catch {
            await MainActor.run { refusal = String(describing: error) }
            return false
        }
    }

    /// One plan at a time: callers go through `Planner`.
    static func sync(_ p: Preferences, now: Date = Date()) async {
        let stored = SettingsStore.defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        var wanted: [String: TimerWindow] = [:]
        let log = WorshipFile.load().log
        if authorized { for w in alarmMoments(from: now, prefs: p, prayed: { q, at in log.prayed(WorshipDay.of(q, at: at, p), q) }) { wanted[w.alarmKey(p.sound(w.prayer)) + (p.hideDetails ? ":h" : "") + (p.sound(w.prayer) == .custom ? ":" + p.customSoundName : "")
            + (p.isJumuah(PrayerEvent(prayer: w.prayer, time: w.adhan)) ? ":j" : "") + ":" + p.accent.rawValue + ":" + (Locale.current.language.languageCode?.identifier ?? "")] = w } }
        var wakes: [String: Date] = [:]
        if authorized { for at in wakeMoments(from: now, prefs: p) { wakes["wake:\(p.wakeBefore.rawValue):\(Int(at.timeIntervalSince1970)):\(p.accent.rawValue):\(p.hideDetails):\(p.hour24):\(p.digits):\(Locale.current.language.languageCode?.identifier ?? "")"] = at } }
        var kept: [String: String] = [:], refused = false
        // Only alarms the system still holds count (a restored phone or a withdrawn permission has none).
        let held = (try? AlarmManager.shared.alarms).map { Set($0.map(\.id)) }
        for (id, raw) in stored {
            if wanted[id] != nil || wakes[id] != nil, let uuid = UUID(uuidString: raw), held?.contains(uuid) ?? true { kept[id] = raw }
            else if let uuid = UUID(uuidString: raw), ringing(uuid) { kept[id] = raw }
            else if let uuid = UUID(uuidString: raw) { try? AlarmManager.shared.cancel(id: uuid) }
        }
        // The nearest first, should iOS take only some.
        for (id, w) in wanted.sorted(by: { $0.value.target < $1.value.target }) where kept[id] == nil {
            let name = p.prayerName(PrayerEvent(prayer: w.prayer, time: w.adhan))
            let title = LocalizedStringResource(stringLiteral: p.hideDetails ? T("system_private_alert") : T(w.kind == .adhan ? "alarm_adhan" : "alarm_iqama", name))
            let alert = AlarmPresentation.Alert(title: title, secondaryButton: nil, secondaryButtonBehavior: nil)
            let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: NajwaAlarmData(prayer: w.prayer.rawValue, kind: w.kind), tintColor: Madar.green)
            let sound: AlertConfiguration.AlertSound = w.kind == .adhan ? AdhanFiles.name(p.sound(w.prayer)).map { .named($0) } ?? .default : .default
            let configuration = AlarmManager.AlarmConfiguration<NajwaAlarmData>(countdownDuration: nil, schedule: .fixed(w.target), attributes: attributes, sound: sound)
            let uuid = UUID()
            do { _ = try await AlarmManager.shared.schedule(id: uuid, configuration: configuration); kept[id] = uuid.uuidString } catch { refused = true }
        }
        for (id, at) in wakes.sorted(by: { $0.value < $1.value }) where kept[id] == nil {
            let title = p.hideDetails ? T("system_private_alert") : T(p.wakeBefore == .fajr ? "wake_title_fajr_ios" : "wake_title_sunrise_ios", NajwaFormat.time(at.addingTimeInterval(Double(p.wakeMinutes) * 60), p))
            let alert = AlarmPresentation.Alert(title: LocalizedStringResource(stringLiteral: title), secondaryButton: nil, secondaryButtonBehavior: nil)
            let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: NajwaAlarmData(prayer: Prayer.fajr.rawValue, kind: .adhan), tintColor: Madar.green)
            let uuid = UUID()
            do { _ = try await AlarmManager.shared.schedule(id: uuid, configuration: AlarmManager.AlarmConfiguration<NajwaAlarmData>(countdownDuration: nil, schedule: .fixed(at), attributes: attributes, sound: .default)); kept[id] = uuid.uuidString } catch { refused = true }
        }
        SettingsStore.defaults.set(kept, forKey: key)
        // Nothing may ring that the settings no longer ask for.
        let mine = Set(kept.values.compactMap { UUID(uuidString: $0) })
        for alarm in (try? AlarmManager.shared.alarms) ?? [] where !mine.contains(alarm.id) && alarm.state == .scheduled { try? AlarmManager.shared.cancel(id: alarm.id) }
        let outcome = refused
        await MainActor.run { failed = outcome }
    }
}

/// Plans notifications, timers and alarms one run after another; a newer wish replaces the one waiting.
actor Planner {
    static let shared = Planner()
    private var running: Task<Void, Never>?
    private var generation = 0
    func plan(_ prefs: Preferences, foreground: Bool = true) async {
        guard SettingsStore.setupDone else { return }
        generation += 1
        running?.cancel()
        let before = running
        let task = Task {
            _ = await before?.value
            if Task.isCancelled { return }
            // The timers stand on their own: nothing slow in the alerts holds them back.
            async let timers: Void = PrayerTimers.sync(prefs, foreground: foreground)
            // Alarms first: a notification is silent only where an alarm really rings.
            await PrayerAlarms.sync(prefs)
            for pause in [0, 5, 20] {
                if pause > 0 { try? await Task.sleep(for: .seconds(pause)) }
                if Task.isCancelled { break }
                if await NotificationScheduler.reschedule(prefs) { break }
            }
            await timers
        }
        running = task
        let mine = generation
        await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        // Replaced by a newer plan: wait for that one.
        if mine != generation, !Task.isCancelled { await running?.value }
    }
}

// MARK: Silence

/// iOS does not let apps change the ringer, so Najwa runs the person's own Shortcut (Set Focus for N minutes).
enum PrayerSilence {
    /// The shortcut as its owner shares it from iPhone (Share → Copy iCloud Link): with it, adding the silence is one tap.
    /// Only a link on Apple's own icloud.com/shortcuts belongs here.
    /// Shared from the owner's iPhone. Its first step is Najwa's own action, so the link must come from a build with the
    /// same bundle identifier as the one people install (made again from the TestFlight or App Store build).
    static let link: URL? = URL(string: "https://www.icloud.com/shortcuts/c8cde3a1dbec468b87c0675e4013099c")
    private static let untilKey = "najwa.silence.until", readyKey = "najwa.silence.ready"
    /// The shortcut ran once: the settings page says so.
    static var ready: Bool {
        get { SettingsStore.defaults.bool(forKey: readyKey) }
        set { SettingsStore.defaults.set(newValue, forKey: readyKey) }
    }
    /// The button joined the alerts once: switched off by hand afterwards, it stays off.
    static let offeredKey = "najwa.silence.offered"
    private static let answerKey = "najwa.silence.answer"
    /// The shortcut's answer carries the token Najwa sent a moment ago.
    /// When Najwa asked, if the answer is to its own request; nil for a link from anywhere else.
    static func answered(_ url: URL) -> Double? {
        let t = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "t" }?.value
        guard let saved = SettingsStore.defaults.array(forKey: answerKey), saved.count == 2, let token = saved[0] as? String, let at = saved[1] as? Double,
              t == token, Date().timeIntervalSince1970 - at < 600 else { return nil }
        SettingsStore.defaults.removeObject(forKey: answerKey)
        return at
    }
    /// The shortcut came back having run Najwa's own step since [at]: the Focus step after it had its end time.
    /// A shortcut that comes back without it (emptied, or another of the same name) silenced nothing.
    static func served(since at: Double) -> Bool { SettingsStore.defaults.bool(forKey: portableKey) || SettingsStore.defaults.double(forKey: servedKey) >= at - 1 }
    /// The person made the shortcut that works without Najwa's step.
    static let portableKey = "najwa.silence.portable"
    static let servedKey = "najwa.silence.served"
    /// The automation answered an adhan (or the trial) lately. Adhan comes five times a day, so three days without it
    /// means the automation was switched off or deleted: the page must not go on saying it works.
    static var automationSeen: Bool { let t = lastAutomation; return t > 0 && Date().timeIntervalSince1970 - t < 3 * 86_400 && sameWords && !missed }
    /// An adhan or a trial came after the last time the automation ran, and it did not run: deleted, switched off, or the
    /// phone was off. Said at once, not after three quiet days.
    static var missed: Bool {
        let d = SettingsStore.defaults, now = Date().timeIntervalSince1970, last = lastAutomation, tried = d.double(forKey: trialAtKey)
        // A trial begun after a miss proves nothing until it is answered.
        if d.double(forKey: missedAtKey) > last { return true }
        guard last > 0 else { return false }
        if tried > last, now > tried + 100 { return true }
        guard d.bool(forKey: SilenceNote.byAlertKey) else { return false }
        return (d.array(forKey: expectedKey) as? [Double] ?? []).contains { $0 > last + 10 && $0 < now - 180 }
    }
    static let trialAtKey = "najwa.silence.tried", missedAtKey = "najwa.silence.missed", expectedKey = "najwa.silence.expected"
    /// The adhans to be answered by the automation, as iOS holds their alerts: those already called are kept, to be asked about.
    static func expect(_ adhans: [Date], now: Date) {
        let d = SettingsStore.defaults, n = now.timeIntervalSince1970
        let called = (d.array(forKey: expectedKey) as? [Double] ?? []).filter { $0 <= n }.suffix(5)
        d.set(Array(called) + adhans.map(\.timeIntervalSince1970).filter { $0 > n }.sorted(), forKey: expectedKey)
    }
    /// The one-tap automation was handed to Shortcuts: "Silence now" runs it by name once it is known to be there,
    /// so closing the share sheet changes nothing.
    static let offeredNameKey = "najwa.silence.offeredname"
    static var nameWaits: Bool { SettingsStore.defaults.double(forKey: offeredNameKey) > 0 }
    /// The automation waits for the adhan's words in the language it was added in: in another it hears nothing.
    private static var sameWords: Bool { SettingsStore.defaults.string(forKey: "najwa.silence.automation.lang").map { $0 == Bundle.main.preferredLocalizations.first } ?? true }
    /// It worked, and only the app's language changed since.
    static var otherLanguage: Bool { lastAutomation > 0 && !sameWords }
    /// It worked once, but not lately.
    static var automationStale: Bool { lastAutomation > 0 && !automationSeen }
    static var lastAutomation: Double { SettingsStore.defaults.double(forKey: automationSeenKey) }
    static let automationSeenKey = "najwa.silence.automation"
    /// The one shortcut that does it all on iOS 27: it starts with each adhan alert, and runs by name for "Silence now".
    static var adhanName: String { T("silence_adhan_shortcut_ios") }
    /// Until when Najwa's last request asked for silence.
    static var askedUntil: Date? { (SettingsStore.defaults.array(forKey: untilKey) as? [Double]).flatMap { $0.count == 2 ? Date(timeIntervalSince1970: $0[1]) : nil } }
    /// The shortcut did not run: its request must not answer a later automation.
    static func forget() { SettingsStore.defaults.removeObject(forKey: untilKey) }
    /// The silence asked to end now, rather than tried for a minute.
    static let endingKey = "najwa.silence.ending"
    @MainActor static func end(_ prefs: Preferences) { run(prefs, minutes: 1); SettingsStore.defaults.set(true, forKey: endingKey) }
    /// A shortcut added from a file keeps the file's name, in which iOS writes a letter and its mark apart ("أ" as an alef
    /// and a hamza). Shortcuts compares names mark by mark, so the same name typed the usual way is not found.
    private static let splitKey = "najwa.silence.name.split", triedKey = "najwa.silence.name.tried", retriedKey = "najwa.silence.name.retried"
    private static func named(_ prefs: Preferences) -> String {
        let name = prefs.silenceShortcutName.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? adhanName : name
    }
    /// Not found by its name written one way: asked for once more, written the other way. False when both were tried.
    @MainActor static func again(_ prefs: Preferences, _ url: URL) -> Bool {
        let name = named(prefs)
        guard !SettingsStore.defaults.bool(forKey: retriedKey), Array(name.precomposedStringWithCanonicalMapping.unicodeScalars) != Array(name.decomposedStringWithCanonicalMapping.unicodeScalars),
              let m = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "m" })?.value.flatMap({ Int($0) }), (1...360).contains(m) else { return false }
        run(prefs, minutes: m, retry: true)
        return true
    }
    /// The way of writing that found it is the one used from now on.
    static func found() { SettingsStore.defaults.set(SettingsStore.defaults.bool(forKey: triedKey), forKey: splitKey); SettingsStore.defaults.removeObject(forKey: lostKey) }
    /// Asked for by its name, it was not there: the way to add it is shown again until it runs.
    private static let lostKey = "najwa.silence.lost"
    static var lost: Bool {
        get { SettingsStore.defaults.bool(forKey: lostKey) }
        set { SettingsStore.defaults.set(newValue, forKey: lostKey) }
    }
    /// The steps to link it are the person's own (before iOS 27, or a copy that carries no automation).
    static var linkedByHand: Bool { if #available(iOS 27, *) { return adhanFile == nil } else { return true } }
    @MainActor static func run(_ prefs: Preferences, minutes: Int, retry: Bool = false) {
        if !retry { SettingsStore.defaults.removeObject(forKey: endingKey) }
        let plain = named(prefs), split = (SettingsStore.defaults.object(forKey: splitKey) as? Bool ?? (plain == adhanName)) != retry
        SettingsStore.defaults.set(split, forKey: triedKey); SettingsStore.defaults.set(retry, forKey: retriedKey)
        let token = UUID().uuidString
        SettingsStore.defaults.set([token, Date().timeIntervalSince1970], forKey: answerKey)
        // For the shortcut's step «End of prayer silence»: until when this time.
        SettingsStore.defaults.set([Date().timeIntervalSince1970, Date().addingTimeInterval(Double(minutes) * 60).timeIntervalSince1970], forKey: untilKey)
        var c = URLComponents(string: "shortcuts://x-callback-url/run-shortcut")
        c?.queryItems = [URLQueryItem(name: "name", value: split ? plain.decomposedStringWithCanonicalMapping : plain.precomposedStringWithCanonicalMapping), URLQueryItem(name: "input", value: "text"), URLQueryItem(name: "text", value: String(minutes)),
                         URLQueryItem(name: "x-success", value: "najwa://silenced?t=\(token)&m=\(minutes)"), URLQueryItem(name: "x-error", value: "najwa://silence-missing?t=\(token)&m=\(minutes)")]
        if let url = c?.url { UIApplication.shared.open(url) }
    }
}

extension PrayerSilence {
    /// The iCloud link was shared from a build with this identifier: only there does Shortcuts find Najwa's own step in it.
    static let linkBundle = "org.najwa.app.33P4AVUWJX"
    /// The shortcut itself, carried inside Najwa and signed for anyone. Its first step is Najwa's own, so it needs no link
    /// that could go stale, only Najwa installed. Named as Najwa calls it, since Shortcuts keeps the file's name.
    static let file: URL? = {
        guard let source = Bundle.main.url(forResource: "NajwaSilence", withExtension: "shortcut") else { return nil }
        let named = FileManager.default.temporaryDirectory.appendingPathComponent("صمت نجوى.shortcut")
        try? FileManager.default.removeItem(at: named)
        return (try? FileManager.default.copyItem(at: source, to: named)).map { named } ?? source
    }()
    /// How this build adds the shortcut: the shared link where it belongs, else the copy inside the app.
    static var usesLink: Bool { link != nil && Bundle.main.bundleIdentifier == linkBundle }
    static var canAdd: Bool { usesLink || file != nil }
    /// The adhan automation itself, carried inside Najwa and signed for anyone: Shortcuts on iOS 27 brings its trigger
    /// (an alert from Najwa whose title holds the adhan's words) with it, so linking silence to the adhan takes one tap.
    /// One per language, since the words it waits for are those of Najwa's own alert.
    static var adhanFile: URL? {
        // The shortcut names the app it belongs to: in a copy signed under another name it would find nothing.
        guard Bundle.main.bundleIdentifier == "org.najwa.app", let source = Bundle.main.url(forResource: "NajwaAdhan", withExtension: "shortcut") else { return nil }
        let named = FileManager.default.temporaryDirectory.appendingPathComponent(T("silence_adhan_shortcut_ios") + ".shortcut")
        try? FileManager.default.removeItem(at: named)
        return (try? FileManager.default.copyItem(at: source, to: named)).map { named } ?? source
    }
}

// MARK: Location and compass

/// One location on request, and the compass while the qibla page is open. Nothing is stored but the chosen city.
@MainActor
final class LocationModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var location: CLLocation?
    @Published var heading: Double?
    @Published var accuracy: Double = -1
    @Published var denied = false
    @Published var busy = false
    @Published var failed = false
    /// True north is known; otherwise the needle follows magnetic north.
    @Published var magnetic = false
    /// Only an approximate place is known (Precise Location is off): enough for the city, not for the qibla.
    @Published var rough = false
    /// Location Services are off for the whole iPhone, not only for Najwa.
    @Published var servicesOff = false
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }
    var hasCompass: Bool { CLLocationManager.headingAvailable() }
    /// Says, without asking anything, whether the location can be had: denied for Najwa, or off for the whole phone.
    func checkAccess() {
        let status = manager.authorizationStatus
        denied = status == .denied || status == .restricted
        Task.detached { let on = CLLocationManager.locationServicesEnabled(); await MainActor.run { self.servicesOff = !on } }
    }
    var undetermined: Bool { manager.authorizationStatus == .notDetermined }
    func locate() {
        busy = true
        denied = false
        failed = false
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: denied = true; busy = false; checkAccess()
        default: fix()
        }
    }
    private var compassOn = false
    /// True north is known only while location updates run.
    private func fix() { if compassOn { manager.stopUpdatingLocation(); manager.startUpdatingLocation() } else { manager.requestLocation() } }
    func startCompass() {
        guard hasCompass else { return }
        compassOn = true
        // The best fix while the qibla is open: near Makkah a hundred metres turns the needle by degrees.
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.headingFilter = 0.5
        orient()
        manager.startUpdatingHeading()
        // With permission already given, a location lets the compass point to true north.
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways { manager.startUpdatingLocation() }
    }
    func stopCompass() { compassOn = false; manager.stopUpdatingHeading(); manager.stopUpdatingLocation(); manager.desiredAccuracy = kCLLocationAccuracyHundredMeters }
    /// The compass follows the way the screen is turned (iPad).
    func orient() {
        let o = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.effectiveGeometry.interfaceOrientation }.first ?? .portrait
        manager.headingOrientation = switch o { case .landscapeLeft: .landscapeRight; case .landscapeRight: .landscapeLeft; case .portraitUpsideDown: .portraitUpsideDown; default: .portrait }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            // Allowed while the qibla is open: the location follows at once, with true north.
            if (status == .authorizedWhenInUse || status == .authorizedAlways) && self.compassOn { self.denied = false; self.manager.startUpdatingLocation() }
            // Turned on again in Settings: the notice goes with it.
            if status != .notDetermined { self.checkAccess() }
            guard self.busy else { return }
            if status == .authorizedWhenInUse || status == .authorizedAlways { self.fix() }
            else if status == .denied || status == .restricted { self.denied = true; self.busy = false }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last(where: { $0.horizontalAccuracy >= 0 }) else { return }
        Task { @MainActor in
            // For the qibla only a real fix counts: a rough one, kilometres wide, would turn it by degrees near Makkah. For the city it is enough.
            let wide = last.horizontalAccuracy > 1000
            // Said only when Precise Location is really off; a wide first fix with it on is followed by a better one.
            self.rough = wide && self.manager.accuracyAuthorization == .reducedAccuracy
            if wide && self.compassOn { self.busy = false; return }
            if let now = self.location, now.horizontalAccuracy < last.horizontalAccuracy, now.distance(from: last) < last.horizontalAccuracy, last.timestamp.timeIntervalSince(now.timestamp) < 60 { self.busy = false; return }
            self.location = last; self.busy = false; self.failed = false
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in if self.busy { self.failed = true }; self.busy = false }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading h: CLHeading) {
        let value = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading, acc = h.headingAccuracy, magnetic = h.trueHeading < 0
        Task { @MainActor in
            self.accuracy = acc; self.magnetic = magnetic
            // A negative accuracy is iOS saying the reading is not valid: the needle waits for calibration instead of pointing wrong.
            self.heading = acc >= 0 ? value : nil
        }
    }
    /// Lets iOS show its figure-eight calibration whenever the compass is unsure, the surest way to an exact qibla.
    nonisolated func locationManagerShouldDisplayHeadingCalibration(_ manager: CLLocationManager) -> Bool {
        guard let h = manager.heading else { return true }
        return h.headingAccuracy < 0 || h.headingAccuracy > 15
    }
}

// MARK: Sound preview

@MainActor
final class AdhanPreview: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var playing: AdhanSound?
    private var player: AVAudioPlayer?
    func toggle(_ sound: AdhanSound) {
        if playing == sound { stop(); return }
        let file: URL? = switch sound { case .adhan1: Bundle.main.url(forResource: "adhan_1", withExtension: "m4a"); case .adhan2: Bundle.main.url(forResource: "adhan_2", withExtension: "m4a"); case .custom: AdhanFiles.hasCustom ? AdhanFiles.custom : nil; default: nil }
        guard let url = file else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.delegate = self
        guard player?.play() == true else { stop(); return }
        playing = sound
    }
    func stop() {
        guard player != nil else { playing = nil; return }
        player?.stop(); player = nil; playing = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.stop() } }
}

enum Haptic {
    @MainActor static func tap(_ on: Bool) { if on { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    /// A step along the way: firmer than a tap, quieter than done.
    @MainActor static func step(_ on: Bool) { if on { UIImpactFeedbackGenerator(style: .medium).impactOccurred() } }
    @MainActor static func done(_ on: Bool) { if on { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
}
