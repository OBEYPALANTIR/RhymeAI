package com.rhymeai.app

import org.junit.runner.Description
import org.junit.runner.notification.RunListener

/** Every instrumented launch opens where its test expects; found through META-INF/services. */
class NoTutorialRunListener : RunListener() {
    override fun testRunStarted(description: Description?) {
        TutorialTestHooks.showsOnLaunch = false
    }
}
