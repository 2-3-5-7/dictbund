package org.dictbund.dictbund

class MainActivity : BaseDictBundActivity() {
    override fun onStart() {
        super.onStart()
        onScreen = this
        SelectionLookupService.running?.askForLog()
    }

    override fun onStop() {
        if (onScreen === this) onScreen = null
        super.onStop()
    }

    companion object {
        /** The full app while it can be seen, also beside another app. */
        var onScreen: MainActivity? = null
            private set
    }
}
