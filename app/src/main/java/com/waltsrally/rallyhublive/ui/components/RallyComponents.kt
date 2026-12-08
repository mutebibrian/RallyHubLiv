package com.waltsrally.rallyhublive.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ExitToApp
import androidx.compose.material.icons.filled.ArrowDropDown
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Place
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.R
import com.waltsrally.rallyhublive.data.models.RhlSection
import com.waltsrally.rallyhublive.ui.theme.*
import kotlinx.coroutines.delay
import java.time.LocalTime
import java.time.format.DateTimeFormatter

// ─────────────────────────────────────────────────────────────────────────────
// Logo
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun RallyLogo(modifier: Modifier = Modifier) {
    Image(
        painter            = painterResource(R.drawable.rally_hub_logo),
        contentDescription = "RallyHub",
        modifier           = modifier
    )
}

// ─────────────────────────────────────────────────────────────────────────────
// Top bar shared by marshal and driver screens
// ─────────────────────────────────────────────────────────────────────────────

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RallyTopBar(
    roleLabel: String,
    userLine:  String,
    onLogout:  () -> Unit,
    actions:   @Composable RowScope.() -> Unit = {}
) {
    var confirmLogout by remember { mutableStateOf(false) }

    Column {
        TopAppBar(
            title = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    RallyLogo(Modifier.height(30.dp))
                    Spacer(Modifier.width(10.dp))
                    Column {
                        LivePill()
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text     = "$roleLabel · $userLine",
                            color    = InkMuted,
                            fontSize = 12.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                }
            },
            actions = {
                actions()
                IconButton(onClick = { confirmLogout = true }) {
                    Icon(
                        Icons.AutoMirrored.Filled.ExitToApp,
                        contentDescription = "Log out",
                        tint = InkMuted
                    )
                }
            },
            colors = TopAppBarDefaults.topAppBarColors(containerColor = CardBg)
        )
        HorizontalDivider(color = CardBorder)
    }

    if (confirmLogout) {
        AlertDialog(
            onDismissRequest = { confirmLogout = false },
            containerColor   = CardBg,
            title = { Text("Log out?", fontWeight = FontWeight.Bold) },
            text  = { Text("You'll need to sign in again to record times.", color = InkMuted) },
            confirmButton = {
                TextButton(onClick = { confirmLogout = false; onLogout() }) {
                    Text("Log out", color = BrandRed, fontWeight = FontWeight.Bold)
                }
            },
            dismissButton = {
                TextButton(onClick = { confirmLogout = false }) {
                    Text("Cancel", color = InkMuted)
                }
            }
        )
    }
}

@Composable
fun LivePill() {
    Row(
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(BrandRed)
            .padding(horizontal = 7.dp, vertical = 1.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            Modifier
                .size(5.dp)
                .clip(CircleShape)
                .background(Color.White)
        )
        Spacer(Modifier.width(4.dp))
        Text("LIVE", color = Color.White, fontSize = 9.sp, fontWeight = FontWeight.ExtraBold, letterSpacing = 1.sp)
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Clock
// ─────────────────────────────────────────────────────────────────────────────

/** Ticking wall-clock string, updated once a second. */
@Composable
fun rememberClock(pattern: String = "HH:mm:ss"): String {
    val formatter = remember(pattern) { DateTimeFormatter.ofPattern(pattern) }
    var clock by remember { mutableStateOf(LocalTime.now().format(formatter)) }
    LaunchedEffect(formatter) {
        while (true) {
            clock = LocalTime.now().format(formatter)
            delay(1000)
        }
    }
    return clock
}

/** Blue hero panel holding the big clock, the section selector and an optional trailing badge. */
@Composable
fun ClockPanel(
    clock:    String,
    section:  RhlSection?,
    onPickSection: () -> Unit,
    modifier: Modifier = Modifier,
    trailing: @Composable () -> Unit = {}
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .clip(MaterialTheme.shapes.large)
            .background(BrandGradient)
            .padding(16.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text("LOCAL TIME", color = Color.White.copy(alpha = 0.65f), style = MaterialTheme.typography.labelSmall)
                Text(
                    text       = clock,
                    color      = Color.White,
                    fontSize   = 36.sp,
                    fontWeight = FontWeight.Bold,
                    fontFamily = FontFamily.Monospace
                )
            }
            trailing()
        }
        Spacer(Modifier.height(12.dp))
        SectionSelector(section = section, onClick = onPickSection, onDark = true)
    }
}

// ─────────────────────────────────────────────────────────────────────────────
// Section selector + picker
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun SectionSelector(section: RhlSection?, onClick: () -> Unit, onDark: Boolean = false) {
    val bg = if (onDark) Color.White.copy(alpha = 0.14f) else CardBg
    val titleColor = if (onDark) Color.White else Ink
    val subColor = if (onDark) Color.White.copy(alpha = 0.7f) else InkMuted
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(MaterialTheme.shapes.medium)
            .background(bg)
            .then(if (onDark) Modifier else Modifier.border(1.dp, CardBorder, MaterialTheme.shapes.medium))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        CodeBadge(section?.sectionCode ?: "—", onDark = onDark)
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(
                text       = section?.sectionName ?: "Select a section",
                color      = titleColor,
                fontSize   = 15.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines   = 1,
                overflow   = TextOverflow.Ellipsis
            )
            if (section != null) {
                Text(
                    "${section.distanceKm} km · Leg ${section.leg}",
                    color = subColor, fontSize = 12.sp
                )
            }
        }
        Icon(Icons.Default.ArrowDropDown, contentDescription = "Change section", tint = subColor)
    }
}

@Composable
fun CodeBadge(code: String, onDark: Boolean = false) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(if (onDark) Color.White else BrandBlueLight)
            .padding(horizontal = 8.dp, vertical = 4.dp)
    ) {
        Text(code, color = BrandBlue, fontSize = 12.sp, fontWeight = FontWeight.ExtraBold)
    }
}

@Composable
fun SectionPickerDialog(
    sections:   List<RhlSection>,
    onSelect:   (RhlSection) -> Unit,
    onDismiss:  () -> Unit,
    selectedId: Int? = null
) {
    AlertDialog(
        onDismissRequest = onDismiss,
        containerColor   = CardBg,
        title = { Text("Select section", fontWeight = FontWeight.Bold) },
        text = {
            if (sections.isEmpty()) {
                Text("No sections loaded yet.", color = InkMuted)
            } else {
                LazyColumn(
                    modifier = Modifier.heightIn(max = 420.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    items(sections, key = { it.id }) { section ->
                        val selected = section.id == selectedId
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(MaterialTheme.shapes.small)
                                .background(if (selected) BrandBlueLight else Color.Transparent)
                                .clickable { onSelect(section) }
                                .padding(horizontal = 8.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            CodeBadge(section.sectionCode)
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text(section.sectionName, color = Ink, fontSize = 14.sp, fontWeight = FontWeight.Medium)
                                Text("${section.distanceKm} km · Leg ${section.leg}", color = InkMuted, fontSize = 12.sp)
                            }
                            if (selected) {
                                Icon(Icons.Default.Check, contentDescription = "Selected", tint = BrandBlue)
                            } else {
                                StatusDot(sectionStatusColor(section.status))
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(onClick = onDismiss) { Text("Close", color = InkMuted) }
        }
    )
}

fun sectionStatusColor(status: String): Color = when (status) {
    "running"  -> Warning
    "complete" -> Success
    else       -> InkSubtle
}

@Composable
fun StatusDot(color: Color, size: Int = 10) {
    Box(
        Modifier
            .size(size.dp)
            .clip(CircleShape)
            .background(color)
    )
}

// ─────────────────────────────────────────────────────────────────────────────
// Small building blocks
// ─────────────────────────────────────────────────────────────────────────────

@Composable
fun StatusPill(text: String, color: Color, background: Color) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(50))
            .background(background)
            .padding(horizontal = 10.dp, vertical = 4.dp)
    ) {
        Text(text, color = color, fontSize = 11.sp, fontWeight = FontWeight.Bold)
    }
}

/** A compact "label / value" tile used for counts in the screen headers. */
@Composable
fun StatTile(label: String, value: String, color: Color, modifier: Modifier = Modifier) {
    Column(
        modifier = modifier
            .clip(MaterialTheme.shapes.medium)
            .background(CardBg)
            .border(1.dp, CardBorder, MaterialTheme.shapes.medium)
            .padding(horizontal = 12.dp, vertical = 10.dp)
    ) {
        Text(value, color = color, fontSize = 22.sp, fontWeight = FontWeight.ExtraBold)
        Text(label, color = InkMuted, style = MaterialTheme.typography.labelSmall)
    }
}

@Composable
fun SectionLabel(text: String, modifier: Modifier = Modifier) {
    Text(
        text     = text.uppercase(),
        color    = InkMuted,
        style    = MaterialTheme.typography.labelSmall,
        modifier = modifier.padding(start = 4.dp, top = 4.dp, bottom = 2.dp)
    )
}

/** Title block for list screens (Sections, Board, Admin). */
@Composable
fun ScreenHeader(
    title:    String,
    subtitle: String? = null,
    trailing: @Composable () -> Unit = {}
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 16.dp, end = 8.dp, top = 16.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.titleLarge)
            if (subtitle != null) Text(subtitle, color = InkMuted, fontSize = 13.sp)
        }
        trailing()
    }
}

@Composable
fun EmptyState(
    icon:     ImageVector = Icons.Default.Place,
    title:    String,
    message:  String? = null,
    modifier: Modifier = Modifier,
    action:   (@Composable () -> Unit)? = null
) {
    Column(
        modifier = modifier
            .fillMaxWidth()
            .padding(32.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Box(
            modifier = Modifier
                .size(64.dp)
                .clip(CircleShape)
                .background(BrandBlueLight),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = null, tint = BrandBlue, modifier = Modifier.size(30.dp))
        }
        Spacer(Modifier.height(14.dp))
        Text(title, color = Ink, fontSize = 16.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center)
        if (message != null) {
            Spacer(Modifier.height(4.dp))
            Text(message, color = InkMuted, fontSize = 13.sp, textAlign = TextAlign.Center)
        }
        if (action != null) {
            Spacer(Modifier.height(16.dp))
            action()
        }
    }
}

/** Plain white card with the standard border. */
@Composable
fun RallyCard(
    modifier: Modifier = Modifier,
    border:   BorderStroke = BorderStroke(1.dp, CardBorder),
    color:    Color = CardBg,
    content:  @Composable ColumnScope.() -> Unit
) {
    Surface(
        modifier = modifier,
        shape    = MaterialTheme.shapes.medium,
        color    = color,
        border   = border
    ) {
        Column(content = content)
    }
}

/** "HH:mm:ss" from a server timestamp like "2026-11-21 08:45:54", or null. */
fun clockPart(timestamp: String?): String? =
    timestamp?.takeIf { it.length >= 19 }?.substring(11, 19)
