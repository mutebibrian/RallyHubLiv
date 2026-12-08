package com.waltsrally.rallyhublive.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.Person
import androidx.compose.material.icons.filled.Warning
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.ui.components.RallyLogo
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.AuthViewModel

private enum class LoginMode(val label: String, val apiType: String) {
    MARSHAL("Marshal", "marshal"),
    DRIVER("Driver", "driver")
}

@Composable
fun LoginScreen(viewModel: AuthViewModel) {
    var mode         by remember { mutableStateOf(LoginMode.MARSHAL) }
    var username     by remember { mutableStateOf("") }
    var password     by remember { mutableStateOf("") }
    var showPassword by remember { mutableStateOf(false) }
    val loading      by viewModel.loading.collectAsState()
    val error        by viewModel.error.collectAsState()
    val focusMgr     = LocalFocusManager.current

    LaunchedEffect(mode) {
        username = ""
        password = ""
        viewModel.clearError()
    }

    val canSubmit = username.isNotBlank() && password.isNotBlank() && !loading
    fun submit() {
        focusMgr.clearFocus()
        if (canSubmit) viewModel.login(username.trim(), password, mode.apiType)
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(AppBg)
    ) {
        TabletFrame {
            Column(
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier
                    .fillMaxSize()
                    .systemBarsPadding()
                    .imePadding()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 24.dp)
            ) {
                Spacer(Modifier.height(48.dp))

                // ── Logo ─────────────────────────────────────────────────────
                RallyLogo(Modifier.width(250.dp))
                Spacer(Modifier.height(10.dp))
                Text(
                    "LIVE STAGE TIMING",
                    color = Ink,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.ExtraBold,
                    letterSpacing = 3.sp
                )
                Text("Marshal & Driver Portal", color = InkMuted, fontSize = 13.sp)

                Spacer(Modifier.height(32.dp))

                // ── Role switcher ────────────────────────────────────────────
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(14.dp))
                        .background(Color(0xFFE4E8EF))
                        .padding(4.dp)
                ) {
                    LoginMode.entries.forEach { m ->
                        val selected = mode == m
                        val bg by animateColorAsState(if (selected) CardBg else Color.Transparent, label = "tabBg")
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .then(if (selected) Modifier.shadow(2.dp, RoundedCornerShape(11.dp)) else Modifier)
                                .clip(RoundedCornerShape(11.dp))
                                .background(bg)
                                .clickable { mode = m }
                                .padding(vertical = 11.dp),
                            contentAlignment = Alignment.Center
                        ) {
                            Text(
                                text       = m.label,
                                color      = if (selected) BrandBlue else InkMuted,
                                fontSize   = 15.sp,
                                fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium
                            )
                        }
                    }
                }

                Spacer(Modifier.height(16.dp))

                // ── Login card ───────────────────────────────────────────────
                Surface(
                    modifier        = Modifier.fillMaxWidth(),
                    shape           = RoundedCornerShape(20.dp),
                    color           = CardBg,
                    shadowElevation = 2.dp
                ) {
                    Column(modifier = Modifier.padding(20.dp)) {
                        Text(
                            text       = "${mode.label} sign in",
                            fontSize   = 20.sp,
                            fontWeight = FontWeight.ExtraBold,
                            color      = Ink
                        )
                        Text(
                            text     = if (mode == LoginMode.MARSHAL) "Record start and finish times for your stage."
                                       else "Follow your stage times live.",
                            fontSize = 13.sp,
                            color    = InkMuted
                        )

                        Spacer(Modifier.height(18.dp))

                        OutlinedTextField(
                            value         = username,
                            onValueChange = { username = it },
                            label         = { Text("Username") },
                            leadingIcon   = { Icon(Icons.Default.Person, contentDescription = null) },
                            singleLine    = true,
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Text,
                                imeAction    = ImeAction.Next
                            ),
                            colors   = loginFieldColors(),
                            shape    = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth()
                        )

                        Spacer(Modifier.height(12.dp))

                        OutlinedTextField(
                            value         = password,
                            onValueChange = { password = it },
                            label         = { Text("Password") },
                            leadingIcon   = { Icon(Icons.Default.Lock, contentDescription = null) },
                            trailingIcon  = {
                                TextButton(onClick = { showPassword = !showPassword }) {
                                    Text(if (showPassword) "Hide" else "Show", color = BrandBlue, fontSize = 13.sp)
                                }
                            },
                            singleLine    = true,
                            visualTransformation = if (showPassword) VisualTransformation.None
                                                   else PasswordVisualTransformation(),
                            keyboardOptions = KeyboardOptions(
                                keyboardType = KeyboardType.Password,
                                imeAction    = ImeAction.Done
                            ),
                            keyboardActions = KeyboardActions(onDone = { submit() }),
                            colors   = loginFieldColors(),
                            shape    = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth()
                        )

                        if (error != null) {
                            Spacer(Modifier.height(12.dp))
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(BrandRedLight)
                                    .padding(10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(Icons.Default.Warning, contentDescription = null, tint = BrandRed, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(8.dp))
                                Text(error!!, color = BrandRed, fontSize = 13.sp)
                            }
                        }

                        Spacer(Modifier.height(20.dp))

                        Button(
                            onClick  = { submit() },
                            enabled  = canSubmit,
                            colors   = ButtonDefaults.buttonColors(
                                containerColor         = BrandBlue,
                                disabledContainerColor = BrandBlue.copy(alpha = 0.35f),
                                disabledContentColor   = Color.White
                            ),
                            shape    = RoundedCornerShape(14.dp),
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(54.dp)
                        ) {
                            if (loading) {
                                CircularProgressIndicator(
                                    color       = Color.White,
                                    strokeWidth = 2.dp,
                                    modifier    = Modifier.size(22.dp)
                                )
                            } else {
                                Text(
                                    text       = "Sign in as ${mode.label}",
                                    color      = Color.White,
                                    fontWeight = FontWeight.Bold,
                                    fontSize   = 16.sp
                                )
                            }
                        }
                    }
                }

                Spacer(Modifier.height(24.dp))
                Text(
                    text      = "Trouble signing in? Contact the event's timing control.",
                    color     = InkSubtle,
                    fontSize  = 12.sp,
                    textAlign = TextAlign.Center
                )
                Spacer(Modifier.height(24.dp))
            }
        }
    }
}

@Composable
private fun loginFieldColors() = OutlinedTextFieldDefaults.colors(
    focusedBorderColor      = BrandBlue,
    unfocusedBorderColor    = CardBorder,
    focusedLabelColor       = BrandBlue,
    focusedLeadingIconColor = BrandBlue,
    unfocusedLeadingIconColor = InkSubtle,
    focusedTextColor        = Ink,
    unfocusedTextColor      = Ink,
    cursorColor             = BrandBlue,
    focusedContainerColor   = CardBg,
    unfocusedContainerColor = CardBg
)
