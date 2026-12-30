@file:Suppress("DEPRECATION")
package org.najwa.app.platform

import android.net.Uri
import android.service.notification.Condition
import android.service.notification.ConditionProviderService

/**
 * Android 8 and 9 ask this whether Najwa's silence holds. It does for as long as its rule is there: the rule comes with the
 * silence and is taken away with it ([AndroidAudio]). From Android 10 the app says so itself, and this service is switched off.
 */
class QuietService: ConditionProviderService() {
    override fun onConnected() {}
    override fun onSubscribe(conditionId: Uri) {
        if(conditionId==AndroidAudio.CONDITION)notifyCondition(Condition(conditionId,getString(org.najwa.app.R.string.silence_rule_name_23),Condition.STATE_TRUE))
    }
    override fun onUnsubscribe(conditionId: Uri) {}
}
