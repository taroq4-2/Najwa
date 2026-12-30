package org.najwa.app

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import org.najwa.app.platform.BeforeUnlock

/**
 * The page Android opens from Najwa's own rule in its Do Not Disturb settings: the silence page. It has nothing of its own to
 * show, and it is known before the phone is first unlocked, or Android would not take the rule then.
 */
class QuietRuleActivity: Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if(BeforeUnlock.unlocked(this))startActivity(Intent(Intent.ACTION_VIEW,Uri.parse("najwa://silence"),this,MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        finish()
    }
}
