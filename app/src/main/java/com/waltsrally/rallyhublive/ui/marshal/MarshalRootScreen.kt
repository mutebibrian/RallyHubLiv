package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.foundation.layout.*
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.List
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Settings
import com.waltsrally.rallyhublive.ui.print.PrintIcon
import com.waltsrally.rallyhublive.ui.print.PrintQueue
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.models.UserInfo
import com.waltsrally.rallyhublive.ui.components.RallyTopBar
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.AuthViewModel
import com.waltsrally.rallyhublive.viewmodel.MarshalViewModel

private data class NavItem(val label: String, val icon: ImageVector, val screen: Int = -1)

private val MARSHAL_TABS = listOf(
    NavItem("Start",    Icons.Default.PlayArrow),
    NavItem("Finish",   Icons.Default.CheckCircle),
    NavItem("Sections", Icons.Default.Place),
    NavItem("Board",    Icons.AutoMirrored.Filled.List),
    NavItem("Admin",    Icons.Default.Settings)
)

@Composable
fun MarshalRootScreen(user: UserInfo, auth: AuthViewModel) {
    val appContext = androidx.compose.ui.platform.LocalContext.current.applicationContext
    val vm = remember { MarshalViewModel(appContext) }
    // Opens on the tab used last (a finish terminal reopens on Finish)
    val tabPrefs = remember { appContext.getSharedPreferences("rhl_ui", android.content.Context.MODE_PRIVATE) }
    var selectedScreen by rememberSaveable { mutableIntStateOf(tabPrefs.getInt("marshal_tab", 0)) }
    LaunchedEffect(selectedScreen) { tabPrefs.edit().putInt("marshal_tab", selectedScreen).apply() }
    // POS print station: no starting or finishing here, only printing the times other
    // marshals captured. Tabs: Finish (print only), Board, Admin (Admin keeps the printer settings).
    val station = remember(selectedScreen) { PrintQueue.printStation(appContext) }
    val tabs = if (station) listOf(
        NavItem("Finish", PrintIcon, 1),
        NavItem("Board", Icons.AutoMirrored.Filled.List, 3),
        NavItem("Admin", Icons.Default.Settings, 4)
    ) else MARSHAL_TABS.mapIndexed { i, t -> t.copy(screen = i) }
    if (tabs.none { it.screen == selectedScreen }) selectedScreen = tabs.first().screen

    val error by vm.error.collectAsState()
    val toast by vm.toastMessage.collectAsState()
    val snackbar = remember { SnackbarHostState() }
    var snackIsError by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) { vm.init() }

    // Surface API failures (start/finish/DNF/network) so the marshal knows a time didn't save.
    LaunchedEffect(error) {
        error?.let {
            snackIsError = true
            snackbar.currentSnackbarData?.dismiss()
            snackbar.showSnackbar(it, withDismissAction = true, duration = SnackbarDuration.Long)
            vm.clearError()
        }
    }
    LaunchedEffect(toast) {
        toast?.let {
            snackIsError = false
            snackbar.currentSnackbarData?.dismiss()
            snackbar.showSnackbar(it, duration = SnackbarDuration.Short)
            vm.clearToast()
        }
    }

    Scaffold(
        containerColor = AppBg,
        topBar = {
            RallyTopBar(
                roleLabel = "Marshal",
                userLine  = user.name,
                onLogout  = { auth.logout() }
            )
        },
        snackbarHost = {
            SnackbarHost(snackbar) { data ->
                Snackbar(
                    snackbarData       = data,
                    containerColor     = if (snackIsError) BrandRed else Success,
                    contentColor       = Color.White,
                    dismissActionContentColor = Color.White,
                    shape              = MaterialTheme.shapes.medium
                )
            }
        },
        bottomBar = {
            Column {
                HorizontalDivider(color = CardBorder)
                NavigationBar(containerColor = CardBg, tonalElevation = 0.dp) {
                    tabs.forEach { item ->
                        val selected = selectedScreen == item.screen
                        NavigationBarItem(
                            selected = selected,
                            onClick  = { selectedScreen = item.screen },
                            icon     = { Icon(item.icon, contentDescription = item.label) },
                            label    = {
                                Text(
                                    item.label,
                                    fontSize = 11.sp,
                                    fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium
                                )
                            },
                            colors   = NavigationBarItemDefaults.colors(
                                selectedIconColor   = BrandBlue,
                                selectedTextColor   = BrandBlue,
                                unselectedIconColor = InkSubtle,
                                unselectedTextColor = InkSubtle,
                                indicatorColor      = BrandBlueLight
                            )
                        )
                    }
                }
            }
        }
    ) { padding ->
        Column(modifier = Modifier.padding(padding)) {
            OfflineBanner(vm)
            Box(Modifier.weight(1f)) {
            when (selectedScreen) {
                0 -> StartMarshalScreen(vm = vm)
                1 -> FinishMarshalScreen(vm = vm, marshalName = user.name)
                2 -> SectionsStatusScreen(vm = vm)
                3 -> BoardScreen(vm = vm)
                4 -> AdminScreen(vm = vm)
            }
            }
        }
    }
}
