package com.waltsrally.rallyhublive

import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.animation.Crossfade
import androidx.compose.animation.core.tween
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.core.splashscreen.SplashScreen.Companion.installSplashScreen
import androidx.lifecycle.viewmodel.compose.viewModel
import com.waltsrally.rallyhublive.ui.LoginScreen
import com.waltsrally.rallyhublive.ui.SplashScreen
import com.waltsrally.rallyhublive.ui.driver.DriverRootScreen
import com.waltsrally.rallyhublive.ui.marshal.MarshalRootScreen
import com.waltsrally.rallyhublive.ui.theme.RallyHubTheme
import com.waltsrally.rallyhublive.viewmodel.AuthViewModel

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        CrashReport.install(this)
        installSplashScreen()   // system splash (logo on white) until the first frame
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle     = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT)
        )
        setContent {
            RallyHubTheme {
                CrashReportDialog()
                val auth: AuthViewModel = viewModel()
                val user  by auth.user.collectAsState()
                val ready by auth.ready.collectAsState()
                // Only play the animated splash on a cold start, not on rotation.
                var showSplash by rememberSaveable { mutableStateOf(savedInstanceState == null) }

                if (showSplash) {
                    SplashScreen(ready = ready, onFinished = { showSplash = false })
                } else {
                    val screen = when {
                        user == null            -> "login"
                        user!!.role == "driver" -> "driver"
                        else                    -> "marshal"
                    }
                    Crossfade(targetState = screen, animationSpec = tween(350), label = "root") { s ->
                        when (s) {
                            "login"  -> LoginScreen(viewModel = auth)
                            "driver" -> user?.let { DriverRootScreen(user = it, auth = auth) }
                            else     -> user?.let { MarshalRootScreen(user = it, auth = auth) }
                        }
                    }
                }
            }
        }
    }
}
