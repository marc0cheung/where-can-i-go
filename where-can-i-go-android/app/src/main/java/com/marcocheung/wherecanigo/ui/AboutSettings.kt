package com.marcocheung.wherecanigo.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.os.Build
import android.widget.Toast
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Shape
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R

internal const val repositoryURL = "https://github.com/marc0cheung/where-can-i-go"
internal const val instagramHandle = "wherecanigo_app"

@Composable
internal fun FaqSettings(onFeedback: () -> Unit) {
    val items = listOf(
        R.string.faq_colors_q to R.string.faq_colors_a, R.string.faq_accuracy_q to R.string.faq_accuracy_a,
        R.string.faq_passport_q to R.string.faq_passport_a, R.string.faq_visa_q to R.string.faq_visa_a,
        R.string.faq_travel_q to R.string.faq_travel_a, R.string.faq_data_q to R.string.faq_data_a,
        R.string.faq_dice_q to R.string.faq_dice_a,
    )
    SettingsGroup(null) {
        items.forEachIndexed { index, (q, a) ->
            FaqItem(question = q, answer = a, shape = groupedShape(index, items.size))
        }
    }
    SettingsGroup(null, footer = stringResource(R.string.faq_footer)) {
        SettingsRow(
            R.drawable.ic_send, stringResource(R.string.send_feedback), groupedShape(0, 1),
            tag = "faq-feedback", chevron = true, onClick = onFeedback,
        )
    }
}

@Composable
private fun FaqItem(question: Int, answer: Int, shape: Shape) {
    var expanded by rememberSaveable(question) { mutableStateOf(false) }
    val rotation = animateFloatAsState(
        if (expanded) 180f else 0f,
        animationSpec = tween(200, easing = FastOutSlowInEasing),
        label = "faq-chevron",
    )
    Surface(
        onClick = { expanded = !expanded },
        shape = shape,
        color = listItemColor(),
        modifier = Modifier.fillMaxWidth().testTag("faq-$question"),
    ) {
        Column(Modifier.padding(horizontal = 16.dp, vertical = 14.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(stringResource(question), Modifier.weight(1f), style = MaterialTheme.typography.titleSmall)
                AppIcon(
                    R.drawable.ic_dropdown,
                    Modifier.padding(start = 8.dp).graphicsLayer { rotationZ = rotation.value },
                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
            AnimatedVisibility(
                expanded,
                enter = expandVertically(tween(220, easing = EmphasizedDecelerateEasing)) + fadeIn(tween(180)),
                exit = shrinkVertically(tween(220, easing = EmphasizedDecelerateEasing)) + fadeOut(tween(120)),
            ) {
                Text(
                    stringResource(answer),
                    Modifier.padding(top = 8.dp),
                    style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                )
            }
        }
    }
}

@Composable
internal fun FeedbackSettings(openLink: (String) -> Unit) {
    val context = LocalContext.current
    val copied = stringResource(R.string.diagnostics_copied)
    val diagnosticsLabel = stringResource(R.string.diagnostics_label)
    val language = currentLocale()
    SettingsGroup(null, footer = stringResource(R.string.feedback_intro)) {
        SettingsRow(
            R.drawable.ic_code, stringResource(R.string.open_github_issue), groupedShape(0, 1),
            tag = "feedback-github", external = true,
        ) { openLink("$repositoryURL/issues/new") }
    }
    SettingsGroup(null, footer = stringResource(R.string.feedback_privacy)) {
        SettingsRow(
            R.drawable.ic_copy, stringResource(R.string.copy_diagnostics), groupedShape(0, 1),
            tag = "feedback-diagnostics",
        ) {
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            val diagnostics = "App: ${info.versionName} (${info.longVersionCode})\nAndroid: ${Build.VERSION.RELEASE}\n" +
                "Device: ${Build.MANUFACTURER} ${Build.MODEL}\nLanguage: $language"
            context.getSystemService(ClipboardManager::class.java)
                ?.setPrimaryClip(ClipData.newPlainText(diagnosticsLabel, diagnostics))
            if (Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU) {
                Toast.makeText(context, copied, Toast.LENGTH_SHORT).show()
            }
        }
    }
}

@Composable
internal fun AboutSettings(openLink: (String) -> Unit, onSources: () -> Unit) {
    val context = LocalContext.current
    val info = remember { context.packageManager.getPackageInfo(context.packageName, 0) }
    Column(
        Modifier.fillMaxWidth().padding(top = 8.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Box(
            Modifier.size(88.dp).clip(RoundedCornerShape(24.dp)),
            contentAlignment = Alignment.Center,
        ) {
            Image(
                painterResource(R.drawable.ic_launcher_background),
                contentDescription = null,
                modifier = Modifier.fillMaxSize(),
            )
            Image(
                painterResource(R.drawable.ic_launcher_foreground),
                contentDescription = null,
                modifier = Modifier.requiredSize(132.dp),
            )
        }
        Spacer(Modifier.height(4.dp))
        Text(stringResource(R.string.app_name), style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
        Text(
            stringResource(R.string.version_build, info.versionName.orEmpty(), info.longVersionCode),
            style = MaterialTheme.typography.bodyMedium,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
    }
    Surface(shape = groupedShape(0, 1), color = listItemColor(), modifier = Modifier.fillMaxWidth()) {
        Text(stringResource(R.string.about_intro), Modifier.padding(16.dp), style = MaterialTheme.typography.bodyLarge)
    }
    SettingsGroup(stringResource(R.string.follow_us)) {
        SettingsRow(
            R.drawable.ic_camera, stringResource(R.string.instagram), groupedShape(0, 2),
            supporting = "@$instagramHandle", tag = "about-instagram", external = true,
        ) { openLink("https://www.instagram.com/$instagramHandle/") }
        SettingsRow(
            R.drawable.ic_code, stringResource(R.string.source_code_github), groupedShape(1, 2),
            tag = "about-source", external = true,
        ) { openLink(repositoryURL) }
    }
    SettingsGroup(null) {
        SettingsRow(
            R.drawable.ic_favorite, stringResource(R.string.acknowledgements_sources), groupedShape(0, 2),
            tag = "about-sources", chevron = true, onClick = onSources,
        )
        SettingsRow(
            R.drawable.ic_doc, stringResource(R.string.license), groupedShape(1, 2), tag = "about-license",
            onClick = { openLink("$repositoryURL/blob/main/LICENSE") },
            trailing = {
                Text(stringResource(R.string.license_mit), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                AppIcon(R.drawable.ic_open_in_new, Modifier.size(18.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
            },
        )
    }
}

@Composable
internal fun PrivacySettings() {
    val paragraphs = listOf(
        R.drawable.ic_lock to R.string.privacy_local,
        R.drawable.ic_photo to R.string.privacy_photos,
        R.drawable.ic_globe to R.string.privacy_network,
        R.drawable.ic_upload to R.string.privacy_backup,
        R.drawable.ic_settings to R.string.privacy_system,
    )
    SettingsGroup(null) {
        paragraphs.forEachIndexed { index, (icon, text) ->
            Surface(shape = groupedShape(index, paragraphs.size), color = listItemColor(), modifier = Modifier.fillMaxWidth()) {
                Row(Modifier.padding(16.dp), horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                    IconBadge(icon)
                    Text(stringResource(text), style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
    }
}

@Composable
internal fun SourcesSettings(openLink: (String) -> Unit) {
    FooterText(stringResource(R.string.sources_intro), Modifier.padding(top = 4.dp))
    val policy = listOf(
        Triple(R.string.source_hkg, "source-hkg", "https://www.immd.gov.hk/hkt/service/travel_document/visa_free_access.html"),
        Triple(R.string.source_mac, "source-mac", "https://www.dsi.gov.mo/en/visa"),
        Triple(R.string.policy_sources, "source-policy", "$repositoryURL/tree/main/where-can-i-go-ios/whereCanIGo/Resources/Source"),
    )
    SettingsGroup(stringResource(R.string.policy_sources), footer = stringResource(R.string.wikipedia_attribution)) {
        policy.forEachIndexed { index, (label, tag, url) ->
            SettingsRow(R.drawable.ic_doc, stringResource(label), groupedShape(index, policy.size), tag = tag, external = true) { openLink(url) }
        }
    }
    SettingsGroup(stringResource(R.string.third_party_licenses)) {
        SettingsRow(
            R.drawable.ic_globe, stringResource(R.string.country_boundaries), groupedShape(0, 3),
            supporting = "Natural Earth / datasets/geo-countries · PDDL 1.0", tag = "source-map", external = true,
        ) { openLink("https://github.com/datasets/geo-countries") }
        SettingsRow(
            R.drawable.ic_travel, stringResource(R.string.airport_data_credit), groupedShape(1, 3),
            supporting = "OurAirports", tag = "source-airports", external = true,
        ) { openLink("https://ourairports.com/data/") }
        SettingsRow(
            R.drawable.ic_code, stringResource(R.string.maplibre_license), groupedShape(2, 3),
            supporting = "MapLibre Native · BSD 2-Clause\nAndroidX / Jetpack Compose · Apache 2.0",
            tag = "source-maplibre", external = true,
        ) { openLink("https://github.com/maplibre/maplibre-native/blob/main/LICENSE.md") }
    }
}
