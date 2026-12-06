import SwiftUI
import UIKit
import UserNotifications
import UserNotificationsUI
import NajwaCore

/// A prayer alert, opened with a long press: Najwa's card with the time running.
@objc(NotificationViewController)
final class NotificationViewController: UIViewController, UNNotificationContentExtension {
    private var host: UIHostingController<LiveAlertCard>?
    /// The same card at its own height, only to be measured.
    private var ruler: UIHostingController<AlertCard>?

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(Color(hex: SettingsStore.load().accent.nightEnd))
    }

    func didReceive(_ notification: UNNotification) {
        let info = notification.request.content.userInfo
        guard let prayer = (info["prayer"] as? String).flatMap(Prayer.init(rawValue:)), let at = (info["at"] as? NSNumber)?.doubleValue, at.isFinite else { return }
        // The alert's own facts first: the city, iqama and colours as they were when it was planned.
        var prefs = SettingsStore.load()
        CardFacts.read(info["card"])?.apply(&prefs, prayer)
        DigitStyle.refresh(prefs)
        let model = AlertCardModel(prayer: prayer, adhan: Date(timeIntervalSince1970: at), prefs: prefs)
        let card = LiveAlertCard(model: model)
        ruler = UIHostingController(rootView: AlertCard(model: model))
        ruler?.safeAreaRegions = []
        if let host { host.rootView = card } else {
            let h = UIHostingController(rootView: card)
            h.view.backgroundColor = .clear
            h.safeAreaRegions = []
            addChild(h)
            h.view.frame = view.bounds
            h.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(h.view)
            h.didMove(toParent: self)
            host = h
        }
        fit()
    }
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        fit()
    }
    private func fit() {
        guard let ruler, view.bounds.width > 0 else { return }
        let h = ceil(ruler.sizeThatFits(in: CGSize(width: view.bounds.width, height: 2000)).height)
        if abs(preferredContentSize.height - h) > 0.5 { preferredContentSize = CGSize(width: view.bounds.width, height: h) }
    }
}

struct LiveAlertCard: View {
    let model: AlertCardModel
    var body: some View {
        // Redrawn at each turn; the counter runs by itself between them.
        TimelineView(.explicit([Date(), model.adhan, model.iqama, model.end].sorted())) { c in AlertCard(model: model, now: max(c.date, Date()), fills: true) }
    }
}
