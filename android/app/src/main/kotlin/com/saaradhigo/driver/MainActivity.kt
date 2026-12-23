package com.saaradhigo.driver

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.MediaPlayer
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.telephony.TelephonyManager
import io.flutter.embedding.android.FlutterActivity
import android.os.Bundle
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // The ring of an offer that is up, so it can be stopped when it is answered.
    private var offerRingtone: MediaPlayer? = null
    private val handler = Handler(Looper.getMainLooper())
    private val stopOffer = Runnable { stopOfferAlert() }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        NotificationChannels.create(this)
        showOverLockScreenForOffer(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        showOverLockScreenForOffer(intent)
    }

    // A ride-request notification launches the app from the lock screen (its
    // full-screen intent). Only then is the app shown over the lock screen and
    // the screen turned on; any other launch behaves as usual.
    private fun showOverLockScreenForOffer(intent: Intent?) {
        val payload = intent?.getStringExtra("payload") ?: return
        if (!payload.contains("ride_request")) return
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
    }

    override fun onStop() {
        if (Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(false)
            setTurnScreenOn(false)
        }
        super.onStop()
    }

    override fun onDestroy() {
        stopOfferAlert()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // The app draws its branded placeholder map unless a real key was built in.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "saaradhigo/maps")
            .setMethodCallHandler { call, result ->
                if (call.method == "hasKey") result.success(hasMapsKey())
                else result.notImplemented()
            }
        // The offer ring: sound and vibration as the ringer mode allows, until
        // it is answered; and the permissions a locked phone needs for it.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "saaradhigo/alert")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "offer" -> { offerAlert(); result.success(null) }
                    "stopOffer" -> { stopOfferAlert(); result.success(null) }
                    "offerPermissions" -> result.success(
                        mapOf(
                            "notifications" to notificationsEnabled(),
                            "fullScreen" to canUseFullScreen(),
                        ),
                    )
                    "openFullScreenSettings" -> { openFullScreenSettings(); result.success(null) }
                    "openNotificationSettings" -> { openNotificationSettings(); result.success(null) }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "saaradhigo/device")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "simCountryIso" -> result.success(simCountryIso())
                    "networkCountryIso" -> result.success(networkCountryIso())
                    "sdkInt" -> result.success(Build.VERSION.SDK_INT)
                    else -> result.notImplemented()
                }
            }
    }

    // The SIM's country (ISO, lower case) so sign-in can start on the right market.
    private fun simCountryIso(): String? {
        val tm = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        return tm?.simCountryIso?.takeIf { it.isNotBlank() }
    }

    // The serving network's country, for a phone with no SIM country.
    private fun networkCountryIso(): String? {
        val tm = getSystemService(Context.TELEPHONY_SERVICE) as? TelephonyManager
        return tm?.networkCountryIso?.takeIf { it.isNotBlank() }
    }

    private fun notificationsEnabled(): Boolean {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.areNotificationsEnabled()
    }

    // Android 14+ can revoke the full-screen alert; before that it is granted.
    private fun canUseFullScreen(): Boolean {
        if (Build.VERSION.SDK_INT < 34) return true
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        return nm.canUseFullScreenIntent()
    }

    private fun openFullScreenSettings() {
        val intent = if (Build.VERSION.SDK_INT >= 34) {
            Intent(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT, Uri.parse("package:$packageName"))
        } else {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        }
        startActivity(intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }

    private fun openNotificationSettings() {
        val intent = Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(intent)
    }

    private fun stopOfferAlert() {
        handler.removeCallbacks(stopOffer)
        try {
            offerRingtone?.stop()
            offerRingtone?.release()
        } catch (e: Exception) {
        }
        offerRingtone = null
        val vibrator = if (Build.VERSION.SDK_INT >= 31) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        vibrator.cancel()
    }

    private fun offerAlert() {
        // A new offer replaces the ring of one still sounding.
        stopOfferAlert()
        val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val notifications = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val dnd = notifications.currentInterruptionFilter > NotificationManager.INTERRUPTION_FILTER_ALL
        val mode = if (dnd) AudioManager.RINGER_MODE_SILENT else audio.ringerMode
        if (mode == AudioManager.RINGER_MODE_SILENT) return
        // Never ring for ever if the app never says the offer ended.
        handler.postDelayed(stopOffer, 95_000L)
        if (mode == AudioManager.RINGER_MODE_NORMAL) {
            try {
                // Our own bundled ring (res/raw/sg_ride_ring), looping like a
                // call. The phone's ringtone is not used: a phone with none set
                // played nothing.
                val player = MediaPlayer()
                offerRingtone = player
                resources.openRawResourceFd(R.raw.sg_ride_ring).use { fd ->
                    player.setDataSource(fd.fileDescriptor, fd.startOffset, fd.length)
                }
                player.setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build()
                )
                player.isLooping = true
                player.prepare()
                player.start()
            } catch (e: Exception) {
                // No sound is better than a crash on an offer.
            }
        }
        val vibrator = if (Build.VERSION.SDK_INT >= 31) {
            (getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as VibratorManager).defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            getSystemService(Context.VIBRATOR_SERVICE) as Vibrator
        }
        if (!vibrator.hasVibrator()) return
        // Ring, pause, ring: repeats from the start until the offer is answered.
        val pattern = longArrayOf(0, 800, 400, 800, 400)
        if (Build.VERSION.SDK_INT >= 26) {
            vibrator.vibrate(VibrationEffect.createWaveform(pattern, 0))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(pattern, 0)
        }
    }

    @Suppress("DEPRECATION")
    private fun hasMapsKey(): Boolean {
        val key = try {
            packageManager
                .getApplicationInfo(packageName, PackageManager.GET_META_DATA)
                .metaData?.getString("com.google.android.geo.API_KEY")
        } catch (e: Exception) {
            null
        }?.trim().orEmpty()
        return key.isNotEmpty() &&
            !key.startsWith("\${") &&
            !key.contains("YOUR_", ignoreCase = true) &&
            !key.contains("PLACEHOLDER", ignoreCase = true)
    }
}
