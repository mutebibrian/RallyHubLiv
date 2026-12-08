package com.waltsrally.rallyhublive.ui.marshal

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Place
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.waltsrally.rallyhublive.data.models.RhlSection
import com.waltsrally.rallyhublive.ui.components.*
import com.waltsrally.rallyhublive.ui.theme.*
import com.waltsrally.rallyhublive.viewmodel.MarshalViewModel

@Composable
fun SectionsStatusScreen(vm: MarshalViewModel) {
    val sections by vm.sections.collectAsState()
    val selected by vm.selectedSection.collectAsState()
    val loading  by vm.loading.collectAsState()

    LaunchedEffect(Unit) { vm.loadSections() }

    TabletFrame {
        LazyColumn(
            contentPadding      = PaddingValues(start = 12.dp, end = 12.dp, bottom = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
            modifier            = Modifier.fillMaxSize()
        ) {
            item {
                ScreenHeader(
                    title    = "Sections",
                    subtitle = "KCB NRC 7 • Hoima 2026",
                    trailing = {
                        IconButton(onClick = { vm.loadSections() }) {
                            Icon(Icons.Default.Refresh, contentDescription = "Refresh", tint = BrandBlue)
                        }
                    }
                )
            }

            if (sections.isNotEmpty()) {
                item {
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.padding(bottom = 4.dp)) {
                        StatTile("Running",  "${sections.count { it.status == "running" }}",  Warning,   Modifier.weight(1f))
                        StatTile("Complete", "${sections.count { it.status == "complete" }}", Success,   Modifier.weight(1f))
                        StatTile("Pending",  "${sections.count { it.status !in setOf("running", "complete") }}", InkMuted, Modifier.weight(1f))
                    }
                }
                items(sections, key = { it.id }) { section ->
                    SectionCard(
                        section  = section,
                        isActive = selected?.id == section.id,
                        onTap    = { vm.selectSection(section) }
                    )
                }
            } else if (loading) {
                item {
                    Box(Modifier.fillMaxWidth().padding(48.dp), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator(color = BrandBlue)
                    }
                }
            } else {
                item {
                    EmptyState(
                        icon    = Icons.Default.Place,
                        title   = "No sections",
                        message = "Sections for this event haven't been published yet.",
                        action  = { OutlinedButton(onClick = { vm.loadSections() }) { Text("Try again", color = BrandBlue) } }
                    )
                }
            }
        }
    }
}

@Composable
fun SectionCard(section: RhlSection, isActive: Boolean, onTap: () -> Unit) {
    val statusColor = sectionStatusColor(section.status)
    val statusBg = when (section.status) {
        "running"  -> WarningLight
        "complete" -> SuccessLight
        else       -> AppBg
    }
    RallyCard(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onTap),
        color  = if (isActive) BrandBlueLight else CardBg,
        border = BorderStroke(if (isActive) 2.dp else 1.dp, if (isActive) BrandBlue else CardBorder)
    ) {
        Row(
            modifier = Modifier.padding(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            CodeBadge(section.sectionCode)
            Spacer(Modifier.width(12.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    section.sectionName,
                    color = Ink, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
                    maxLines = 1, overflow = TextOverflow.Ellipsis
                )
                Text(
                    "${section.distanceKm} km · Leg ${section.leg}" + if (isActive) " · Selected" else "",
                    color = if (isActive) BrandBlue else InkMuted,
                    fontSize = 12.sp
                )
            }
            StatusPill(
                text       = section.status.replaceFirstChar { it.uppercase() },
                color      = statusColor,
                background = statusBg
            )
        }
    }
}
