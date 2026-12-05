package io.github.brianchebon.chama_ledger

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import androidx.core.content.ContextCompat
import com.google.android.gms.auth.api.phone.SmsRetriever
import com.google.android.gms.common.api.CommonStatusCodes
import com.google.android.gms.common.api.Status
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * SMS User Consent on the `chama/sms_consent` channel (SPEC §6, docs/native.md).
 *
 * `start` asks Play services to watch for the next text that contains a code and comes from a number that isn't in
 * the person's contacts. When it arrives, Android asks the person whether the app may read that one message; if they
 * allow it, the call answers with the message's text, otherwise with null. Dart finds the code in the text.
 *
 * No READ_SMS or RECEIVE_SMS permission is needed, as Play policy requires. Play services stops watching after five
 * minutes, and the call then answers null. `stop` gives up early, for example when the person leaves the screen.
 */
class SmsConsentHandler(
    private val activity: Activity,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val channel = MethodChannel(messenger, CHANNEL).also { it.setMethodCallHandler(this) }
    private var pending: MethodChannel.Result? = null
    private var receiver: BroadcastReceiver? = null

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "start" -> start(result)
            "stop" -> {
                finish(null)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun start(result: MethodChannel.Result) {
        // A new request replaces one still waiting, which answers null.
        finish(null)
        pending = result

        val consentReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context, intent: Intent) {
                if (intent.action != SmsRetriever.SMS_RETRIEVED_ACTION) {
                    return
                }

                @Suppress("DEPRECATION")
                val status = intent.extras?.get(SmsRetriever.EXTRA_STATUS) as? Status

                if (status?.statusCode != CommonStatusCodes.SUCCESS) {
                    // TIMEOUT after five minutes with no message.
                    finish(null)
                    return
                }

                @Suppress("DEPRECATION")
                val consent = intent.extras?.get(SmsRetriever.EXTRA_CONSENT_INTENT) as? Intent

                try {
                    if (consent == null) finish(null) else activity.startActivityForResult(consent, REQUEST_CODE)
                } catch (e: ActivityNotFoundException) {
                    finish(null)
                }
            }
        }

        receiver = consentReceiver
        // Only Play services may send this broadcast (SEND_PERMISSION), and it comes from outside the app (EXPORTED).
        ContextCompat.registerReceiver(
            activity,
            consentReceiver,
            IntentFilter(SmsRetriever.SMS_RETRIEVED_ACTION),
            SmsRetriever.SEND_PERMISSION,
            null,
            ContextCompat.RECEIVER_EXPORTED,
        )
        // Any sender: the platform's sender ID differs by country and SMS provider.
        SmsRetriever.getClient(activity).startSmsUserConsent(null).addOnFailureListener { finish(null) }
    }

    /** MainActivity passes every activity result here; true when it was the consent screen's. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != REQUEST_CODE) {
            return false
        }

        finish(if (resultCode == Activity.RESULT_OK) data?.getStringExtra(SmsRetriever.EXTRA_SMS_MESSAGE) else null)
        return true
    }

    fun dispose() {
        finish(null)
        channel.setMethodCallHandler(null)
    }

    private fun finish(message: String?) {
        receiver?.let { runCatching { activity.unregisterReceiver(it) } }
        receiver = null
        pending?.success(message)
        pending = null
    }

    companion object {
        const val CHANNEL = "chama/sms_consent"
        private const val REQUEST_CODE = 4711
    }
}
