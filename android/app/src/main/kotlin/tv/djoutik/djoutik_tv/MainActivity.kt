package tv.djoutik.djoutik_tv

import android.app.PictureInPictureParams
import android.content.pm.PackageManager
import android.content.res.Configuration
import android.os.Build
import android.util.Rational
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var playing = false

    private val pictureInPictureSupported: Boolean
        get() = Build.VERSION.SDK_INT >= Build.VERSION_CODES.O &&
            packageManager.hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "tv.djoutik/platform",
        ).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "isTelevision" -> result.success(
                        packageManager.hasSystemFeature(PackageManager.FEATURE_LEANBACK),
                    )
                    "supportsPictureInPicture" -> result.success(pictureInPictureSupported)
                    "setPlaying" -> {
                        playing = call.arguments as Boolean
                        updateAutoEnter()
                        result.success(null)
                    }
                    "enterPictureInPicture" -> {
                        enterSmallWindow()
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        channel?.setMethodCallHandler(null)
        channel = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (playing && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) enterSmallWindow()
    }

    override fun onPictureInPictureModeChanged(active: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(active, newConfig)
        channel?.invokeMethod("pictureInPicture", active)
    }

    private fun updateAutoEnter() {
        if (!pictureInPictureSupported || Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return
        setPictureInPictureParams(
            PictureInPictureParams.Builder()
                .setAspectRatio(Rational(16, 9))
                .setAutoEnterEnabled(playing)
                .build(),
        )
    }

    private fun enterSmallWindow() {
        if (!pictureInPictureSupported || Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val builder = PictureInPictureParams.Builder().setAspectRatio(Rational(16, 9))
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) builder.setAutoEnterEnabled(playing)
        enterPictureInPictureMode(builder.build())
    }
}
