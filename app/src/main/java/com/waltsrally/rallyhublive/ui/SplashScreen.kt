package com.waltsrally.rallyhublive.ui

import androidx.compose.animation.core.*
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.ui.components.RallyLogo
import com.waltsrally.rallyhublive.ui.theme.*
import kotlinx.coroutines.delay

/**
 * Animated in-app splash. It starts with the logo at the same size and place as
 * the system splash (150 dp wide, centred), so the hand-over is seamless, then
 * grows the logo, fades in the tagline and runs a loading stripe.
 *
 * [onFinished] fires once the animation has played and [ready] is true.
 */
@Composable
fun SplashScreen(ready: Boolean, onFinished: () -> Unit) {
    val logoScale   = remember { Animatable(1f) }
    val taglineAlpha = remember { Animatable(0f) }
    var animationDone by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        logoScale.animateTo(1.6f, tween(650, easing = FastOutSlowInEasing))
        taglineAlpha.animateTo(1f, tween(350))
        delay(650)
        animationDone = true
    }
    LaunchedEffect(animationDone, ready) {
        if (animationDone && ready) onFinished()
    }

    // Loading stripe sweeping left → right
    val sweep = rememberInfiniteTransition(label = "sweep")
    val sweepX by sweep.animateFloat(
        initialValue = -0.4f,
        targetValue  = 1f,
        animationSpec = infiniteRepeatable(tween(1100, easing = LinearEasing)),
        label = "sweepX"
    )

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.White),
        contentAlignment = Alignment.Center
    ) {
        RallyLogo(
            Modifier
                .width(150.dp)
                .graphicsLayer {
                    scaleX = logoScale.value
                    scaleY = logoScale.value
                }
        )

        Column(
            modifier = Modifier
                .align(Alignment.Center)
                .padding(top = 190.dp)
                .graphicsLayer { alpha = taglineAlpha.value },
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(
                "LIVE STAGE TIMING",
                color = Ink,
                fontSize = 13.sp,
                fontWeight = FontWeight.ExtraBold,
                letterSpacing = 3.sp
            )
            Spacer(Modifier.height(4.dp))
            Text("Marshal & Driver Portal", color = InkMuted, fontSize = 13.sp)
            Spacer(Modifier.height(22.dp))
            BoxWithConstraints(
                modifier = Modifier
                    .width(160.dp)
                    .height(4.dp)
                    .clip(RoundedCornerShape(2.dp))
                    .background(BrandBlueLight)
            ) {
                Box(
                    Modifier
                        .width(maxWidth * 0.4f)
                        .fillMaxHeight()
                        .graphicsLayer { translationX = sweepX * size.width / 0.4f }
                        .background(Brush.horizontalGradient(listOf(BrandBlue, BrandRed)))
                )
            }
        }
    }
}
