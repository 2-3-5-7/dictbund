package org.dictbund.dictbund

import io.flutter.embedding.android.FlutterActivityLaunchConfigs

class PopupLookupActivity : BaseDictBundActivity() {
    override val isPopupMode: Boolean = true

    override fun getBackgroundMode(): FlutterActivityLaunchConfigs.BackgroundMode =
        FlutterActivityLaunchConfigs.BackgroundMode.transparent
}
