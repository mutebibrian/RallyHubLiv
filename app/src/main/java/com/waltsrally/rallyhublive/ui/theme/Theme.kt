package com.waltsrally.rallyhublive.ui.theme

import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

// ── Brand palette (sampled from the RallyHub logo) ───────────────────────────
val BrandBlue      = Color(0xFF0045C6)
val BrandBlueDark  = Color(0xFF002E8A)
val BrandBlueLight = Color(0xFFE8EFFD)
val BrandRed       = Color(0xFFE3191F)
val BrandRedLight  = Color(0xFFFDECEC)

// ── Neutrals ─────────────────────────────────────────────────────────────────
val Ink        = Color(0xFF111418)   // primary text (logo black)
val InkMuted   = Color(0xFF5B6472)   // secondary text
val InkSubtle  = Color(0xFF98A1AE)   // hints, captions
val AppBg      = Color(0xFFF3F5F9)   // screen background
val CardBg     = Color.White
val CardBorder = Color(0xFFE2E6ED)
val Night      = Color(0xFF0A1022)   // full-screen start overlay

// ── Status ───────────────────────────────────────────────────────────────────
val Success      = Color(0xFF14833B)
val SuccessLight = Color(0xFFE6F5EB)
val Warning      = Color(0xFFD97706)
val WarningLight = Color(0xFFFEF3E2)

/** Blue gradient used for the clock panels and hero cards. */
val BrandGradient = Brush.linearGradient(listOf(BrandBlue, BrandBlueDark))

private val LightColorScheme = lightColorScheme(
    primary            = BrandBlue,
    onPrimary          = Color.White,
    primaryContainer   = BrandBlueLight,
    onPrimaryContainer = BrandBlueDark,
    secondary          = BrandRed,
    onSecondary        = Color.White,
    secondaryContainer = BrandRedLight,
    tertiary           = Success,
    background         = AppBg,
    onBackground       = Ink,
    surface            = CardBg,
    onSurface          = Ink,
    surfaceVariant     = AppBg,
    onSurfaceVariant   = InkMuted,
    surfaceContainer   = CardBg,
    surfaceContainerHigh = CardBg,
    outline            = CardBorder,
    outlineVariant     = CardBorder,
    error              = BrandRed
)

private val RallyTypography = Typography().let { base ->
    base.copy(
        titleLarge  = base.titleLarge.copy(fontWeight = FontWeight.ExtraBold, color = Ink),
        titleMedium = base.titleMedium.copy(fontWeight = FontWeight.Bold),
        labelSmall  = TextStyle(fontSize = 11.sp, fontWeight = FontWeight.Bold, letterSpacing = 1.2.sp)
    )
}

private val RallyShapes = Shapes(
    small  = RoundedCornerShape(10.dp),
    medium = RoundedCornerShape(14.dp),
    large  = RoundedCornerShape(20.dp)
)

/**
 * Constrains content to a max width of 600 dp and centres it horizontally.
 * Keeps the app readable on tablets without changing phone layout at all.
 */
@Composable
fun TabletFrame(modifier: Modifier = Modifier, content: @Composable () -> Unit) {
    Box(
        modifier = modifier.fillMaxSize(),
        contentAlignment = Alignment.TopCenter
    ) {
        Box(
            modifier = Modifier
                .widthIn(max = 600.dp)
                .fillMaxHeight()
        ) {
            content()
        }
    }
}

@Composable
fun RallyHubTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = LightColorScheme,
        typography  = RallyTypography,
        shapes      = RallyShapes,
        content     = content
    )
}
