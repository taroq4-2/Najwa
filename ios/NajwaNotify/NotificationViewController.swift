import SwiftUI
import UIKit
import UserNotifications
import UserNotificationsUI
import NajwaCore

/// A prayer alert, opened with a long press: Najwa's card with the time running.
@objc(NotificationViewController)
final class NotificationViewController: UIViewController, UNNotificationContentExtension {
    private var host: UIHostingController<LiveAlertCard>?

    func didReceive(_ notification: UNNotification) {
        let info = notification.request.content.userInfo, prefs = SettingsStore.load()
        DigitStyle.refresh(prefs)
        guard let prayer = (info["prayer"] as? String).flatMap(Prayer.init(rawValue:)), let at = (info["at"] as? NSNumber)?.doubleValue, at.isFinite else { return }
        let card = LiveAlertCard(model: AlertCardModel(prayer: prayer, adhan: Date(timeIntervalSince1970: at), prefs: prefs))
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
        guard let host, view.bounds.width > 0 else { return }
        let h = ceil(host.sizeThatFits(in: CGSize(width: view.bounds.width, height: 2000)).height)
        if abs(preferredContentSize.height - h) > 0.5 { preferredContentSize = CGSize(width: view.bounds.width, height: h) }
    }
}

struct LiveAlertCard: View {
    let model: AlertCardModel
    var body: some View {
        // Redrawn at each turn; the counter runs by itself between them.
        TimelineView(.explicit([Date(), model.adhan, model.iqama, model.end].sorted())) { c in AlertCard(model: model, now: max(c.date, Date())) }
    }
}
