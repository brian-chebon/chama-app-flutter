package io.github.brianchebon.chama_ledger

import android.content.Intent
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine

// A FragmentActivity, because local_auth shows the system's fingerprint, face or PIN prompt as a fragment
// (docs/native.md).
class MainActivity : FlutterFragmentActivity() {
    private var smsConsent: SmsConsentHandler? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        smsConsent = SmsConsentHandler(this, flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        smsConsent?.dispose()
        smsConsent = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    // The consent screen answers through the classic result API, which Play services' intent still uses.
    @Deprecated("Deprecated in Java")
    @Suppress("DEPRECATION")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (smsConsent?.onActivityResult(requestCode, resultCode, data) != true) {
            super.onActivityResult(requestCode, resultCode, data)
        }
    }
}
