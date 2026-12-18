package PKG
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        ExoPlugin.register(flutterEngine, applicationContext, this)
    }
    override fun onStart() {
        ExoPlugin.onForeground()
        super.onStart()
    }
    override fun onStop() {
        if (!(Build.VERSION.SDK_INT >= 24 && isInPictureInPictureMode)) {
            ExoPlugin.pauseAll()
        }
        super.onStop()
    }
    override fun onDestroy() {
        if (!isChangingConfigurations) {
            ExoPlugin.releaseFor(this)
        }
        super.onDestroy()
    }
}
