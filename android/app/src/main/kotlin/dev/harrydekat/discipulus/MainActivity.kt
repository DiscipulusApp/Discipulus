package dev.harrydekat.discipulus

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.FlutterEngineCache
import com.istornz.live_activities.LiveActivityManagerHolder

class MainActivity: FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        AndroidTvChannel(this, flutterEngine.dartExecutor.binaryMessenger)
        if (AndroidTvChannel.isTv(this)) return
        LiveActivityManagerHolder.instance = CustomLiveActivityManager(this)
        flutterEngine.plugins.add(DNDManagerPlugin())
        FlutterEngineCache.getInstance().put("default_engine", flutterEngine)
    }
}
