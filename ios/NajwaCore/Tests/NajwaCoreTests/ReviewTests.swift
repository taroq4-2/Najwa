import XCTest
@testable import NajwaCore

/// What the December 2026 review found and put right stays right.
final class ReviewTests: XCTestCase {
    private let day = CivilDate(year: 2026, month: 12, day: 23)

    func testGoldAloneIsWeighedByItsOwnNisab() {
        var i = ZakatInput()
        i.gold24 = 60; i.goldPrice = 500; i.silverPrice = 6
        XCTAssertEqual(Zakat.of(i).due, 0, "60 g of gold and nothing else is under 85 g, whatever the silver nisab")
        i.cash = 100
        XCTAssertGreaterThan(Zakat.of(i).due, 0, "with money it is weighed by the lower nisab")
        i = ZakatInput(); i.silver = 600; i.silverPrice = 6; i.goldPrice = 500
        XCTAssertEqual(Zakat.of(i).due, 600 * 6 * 0.025, accuracy: 0.001)
    }
    func testAMissingPriceIsSaid() {
        var i = ZakatInput()
        i.cash = 10_000; i.goldPrice = 500
        XCTAssertEqual(Zakat.of(i).missing, .silver)
        i.silverPrice = 6
        XCTAssertNil(Zakat.of(i).missing); XCTAssertEqual(Zakat.of(i).due, 250, accuracy: 0.001)
    }
    func testThePlaceKeepsItsMosqueAndCorrections() {
        var p = Preferences()
        let home = p.city
        p.iqamaClock[.fajr] = 330; p.offsets[.asr] = 3
        let away = City(name: "Istanbul", latitude: 41.0082, longitude: 28.9784, zone: "Europe/Istanbul")
        p.move(to: away)
        XCTAssertTrue(p.iqamaClock.isEmpty); XCTAssertTrue(p.offsets.isEmpty)
        p.move(to: home)
        XCTAssertEqual(p.iqamaClock[.fajr], 330); XCTAssertEqual(p.offsets[.asr], 3)
    }
    func testTajweedOfNoonMaddAndJoining() {
        func rules(_ t: String, start: Bool = false) -> [Tajweed.Rule] { Tajweed.spans(t, verseStart: start).map(\.rule) }
        XCTAssertTrue(rules("مَن يَقُولُ").contains(.nasal), "noon before ya without its shadda")
        XCTAssertFalse(rules("ٱلۡأٓخِرَةِ").contains(.madd), "a hamza on its alif is no madd")
        XCTAssertTrue(rules("ٱلَّذِينَ").contains(.silent))
        XCTAssertFalse(rules("ٱلَّذِينَ", start: true).first == .silent, "the joining alif is read when one begins with it")
    }
    func testWordsOfAnotherAyahAreNotShownAsThisOnes() {
        let g = Tafsir.glosses("«الحمد لله» جملة خبرية «قل هو» كقوله «رب العالمين» مالك") { "الحمد لله رب العالمين".contains($0) ? $0 : nil }
        XCTAssertEqual(g.map(\.phrase), ["الحمد لله", "رب العالمين"])
        XCTAssertTrue(g[0].meaning.contains("«قل هو» كقوله"))
    }
    func testEachTafsirPhraseLightsItsOwnPlace() {
        // The second "قال" is the one explained, not the first; and a word like another is not mistaken for it.
        let ayah = "وَإِذۡ قَالَ رَبُّكَ لِلۡمَلَٰٓئِكَةِ قَالَ إِنِّيٓ أَعۡلَمُ"
        let g = Tafsir.glosses("«وإذ» واذكر «ربك للملائكة» خطاب «قال» الله «إني أعلم» علم", in: ayah)
        XCTAssertEqual(g.count, 4)
        let place = g[2].place!, at = ayah.index(ayah.startIndex, offsetBy: place.lowerBound)
        XCTAssertTrue(ayah[..<at].contains("لِلۡمَلَٰٓئِكَةِ"))
        XCTAssertFalse(g[1].other)
        // Another reading keeps the commentator's own word.
        let r = Tafsir.glosses("«الكافر» المراد به الجنس", in: "وَسَيَعۡلَمُ ٱلۡكُفَّٰرُ لِمَنۡ")
        XCTAssertEqual(r.first?.phrase, "الكافر"); XCTAssertEqual(r.first?.other, true)
        // Waw read as alif, and the small yeh.
        XCTAssertNotNil(Tafsir.find("وَأَقِيمُواْ ٱلصَّلَوٰةَ وَءَاتُواْ ٱلزَّكَوٰةَ", "وأقيموا الصلاة وآتوا الزكاة"))
        XCTAssertNotNil(Tafsir.find("مِلَّةِ إِبۡرَٰهِـۧمَ حَنِيفٗا", "ملة إبراهيم"))
    }
    func testRoundBracketsAreQuotesWhenThereAreNoOthers() {
        let t = Tafsir.parse("2|286|(لا يكلف الله) أي ما تسعه\n1|1|«بسم الله» (كذا)")
        XCTAssertEqual(t[2286], "«لا يكلف الله» أي ما تسعه"); XCTAssertEqual(t[1001], "«بسم الله» (كذا)")
    }
    func testAdhanAdhkarBeginAgainWithTheNextPrayer() {
        var s = WorshipState(); let d = CivilDate(year: 2026, month: 12, day: 20)
        s.setRemaining(.adhan, [0, 0, 0, 0, 1], d, current: .dhuhr)
        XCTAssertFalse(s.isForAnother(.adhan, .dhuhr, d)); XCTAssertTrue(s.isForAnother(.adhan, .asr, d))
    }
    func testFridaySilenceIsAsChosen() throws {
        var p = Preferences(); p.jumuah = true; p.fridaySilenceMinutes = 15; p.iqamaMinutes[.dhuhr] = 45
        let friday = CivilDate(year: 2026, month: 12, day: 25)
        let e = try XCTUnwrap(PrayerCalculator().calculate(friday, p).events.first { $0.prayer == .dhuhr })
        XCTAssertTrue(p.isJumuah(e)); XCTAssertEqual(p.window(e), 15)
    }
    /// An iqama two hours after its adhan, the furthest a fixed hour may be: the silence still lasts past it, never ends with it.
    func testTheSilenceOutlastsAFarIqama() throws {
        for wait in [1, 60, 114, 115, 116, 118, 120] {
            var p = Preferences(); p.iqamaMinutes[.isha] = wait
            let isha = try XCTUnwrap(PrayerCalculator().calculate(CivilDate(year: 2026, month: 12, day: 15), p).events.last)
            XCTAssertGreaterThanOrEqual(p.sanitized().silence(isha), wait + silenceAfterIqamaMinutes, "\(wait)")
        }
    }
    func testNamesKeepTheirJoiners() {
        XCTAssertEqual(Mosque.clean("می\u{200C}خواہم"), "می\u{200C}خواہم"); XCTAssertEqual(Mosque.clean("क्\u{200D}ष"), "क्\u{200D}ष")
        XCTAssertEqual(Mosque.clean("a\nb\u{202E}c"), "abc")
    }
    func testTheSaiCanWait() {
        var s = ManasikState(); s.hajj = true; s.kind = .ifrad
        for id in ["arrival.ihram", "arrival.enter", "arrival.tawaf", "arrival.maqam"] { s.done.insert(id) }
        XCTAssertEqual(s.next?.id, "arrival.sai")
        s.saiLater = true
        XCTAssertEqual(s.next?.id, "day8.mina")
        XCTAssertTrue(Manasik.steps(s).contains { $0.id == "day10.sai" })
        let old = try? JSONDecoder().decode(ManasikState.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(old?.saiLater, true)
    }
    func testAJourneyUnderWayKeepsItsDates() {
        let late = (0..<400).lazy.map { self.day.adding(days: $0) }.first { Hijri.month($0, offset: 0) == 12 && Hijri.day($0, offset: 0) == 15 }!
        XCTAssertEqual(Manasik.eighth(late, offset: 0, underWay: true), late.adding(days: -7))
        XCTAssertGreaterThan(Manasik.eighth(late, offset: 0)!, late)
    }
    func testTheOccasionOutlivesTheSource() {
        XCTAssertEqual(Dhikr("x", 1, "عند دخول المسجد · مسلم").occasion, "عند دخول المسجد")
        XCTAssertNil(Dhikr("x", 1, "البخاري ومسلم").occasion)
        XCTAssertNil(Dhikr("x", 1, "البقرة ٢٠١").occasion)
        for d in Adhkar.morning + Adhkar.evening + Adhkar.sleep + Adhkar.mosque { XCTAssertFalse(d.source.isEmpty) }
    }
    func testFridayDoesNotBreakTheRawatib() {
        var log = PrayerLog()
        // Ten days, two of them Fridays (or one), the noon sunnah left on Friday.
        for i in 0..<10 {
            let d = day.adding(days: -i)
            for r in Ratiba.allCases where !(d.isoWeekday == 5 && r.prayer == .dhuhr) { log.setRatiba(d, r, true) }
        }
        XCTAssertEqual(log.rawatibStreak(day, jumuah: true), 10)
        XCTAssertLessThan(log.rawatibStreak(day, jumuah: false), 10)
    }
    func testAMosqueUsedAwayDoesNotChangeTheOneAtHome() {
        var p = Preferences()
        let home = p.city, a = MosqueProfile(name: "Home", iqama: [.fajr: 30, .dhuhr: 15, .asr: 15, .maghrib: 5, .isha: 15], jumuah: 40)
        p.use(a)
        p.move(to: City(name: "Istanbul", latitude: 41.0082, longitude: 28.9784, zone: "Europe/Istanbul"))
        p.use(MosqueProfile(name: "Away", iqama: [.fajr: 10, .dhuhr: 10, .asr: 10, .maghrib: 10, .isha: 10], jumuah: 20))
        // "Locate me" on return names a neighbouring town.
        p.move(to: City(name: "Near", latitude: home.latitude + 0.15, longitude: home.longitude, zone: home.zone))
        XCTAssertEqual(p.activeMosque, a.id); XCTAssertEqual(p.iqamaMinutes[.fajr], 30); XCTAssertEqual(p.fridaySilenceMinutes, 40)
    }
    func testAPlanMadeOnTheDayAKhatmaEndsCountsFromTheBeginning() {
        var s = WorshipState()
        s.movePage(598, day)
        for n in 599...604 { s.readPage(n, day) }
        XCTAssertEqual(s.quran.khatmas, 1)
        s.setPlan(days: 30, from: day)
        XCTAssertEqual(s.goal(day), 21)
    }
    func testEveryNightOfTheWeekKeepsItsSuhoor() {
        var p = Preferences()
        p.adhanNotifications = true; p.ramadanMode = true; p.suhoorReminder = true; p.rawatibReminder = true; p.adhkarReminders = true; p.taraweehReminder = true
        let ramadan = (0..<400).lazy.map { self.day.adding(days: $0) }.first { Hijri.month($0, offset: 0) == 9 && Hijri.day($0, offset: 0) == 3 }!
        let list = upcomingAlerts(from: PrayerCalculator().calculate(ramadan, p).time(.dhuhr)!, prefs: p)
        XCTAssertLessThanOrEqual(list.count, 60)
        XCTAssertGreaterThanOrEqual(list.filter { $0.kind == .suhoor }.count, 6)
        XCTAssertGreaterThanOrEqual(list.filter { $0.kind == .adhan }.count, 30)
    }
    func testTheNumberOwedIsTypedWithoutTouchingTodaysPlan() {
        var s = WorshipState()
        s.log.set(day, .fajr, .missed); s.oweMissed(day, .fajr, today: day)
        s.setQada(900)
        XCTAssertEqual(s.log.qada, 900); XCTAssertNil(s.qadaDays[day.description])
        // Correcting the old missed prayer takes nothing from a number typed by hand.
        s.setPrayer(day, .fajr, .onTime)
        XCTAssertEqual(s.log.qada, 900)
        s.setQada(-4); XCTAssertEqual(s.log.qada, 0)
    }
    func testDaysOfRamadanOwedAreKeptAndOldFilesStillOpen() throws {
        var s = WorshipState(); s.fastQada = 6
        XCTAssertEqual(try JSONDecoder().decode(WorshipState.self, from: JSONEncoder().encode(s)).fastQada, 6)
        // A file saved before the field existed keeps everything else.
        s.log.qada = 12
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any])
        old["fastQada"] = nil
        let read = try XCTUnwrap(Tolerant.read(JSONSerialization.data(withJSONObject: old), WorshipState()))
        XCTAssertTrue(read.whole); XCTAssertEqual(read.value.fastQada, 0); XCTAssertEqual(read.value.log.qada, 12)
    }
}
