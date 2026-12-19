package com.marcocheung.wherecanigo.ui

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.util.Log
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.LargeTopAppBar
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.nestedscroll.nestedScroll
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.marcocheung.wherecanigo.R
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.NonCancellable
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException
import java.time.LocalDate

/** Settings destinations, mirroring the iOS `SettingsView` navigation stack. */
private enum class SettingsSection(val depth: Int, val title: Int) {
    Main(0, R.string.settings),
    Sharing(1, R.string.sharing),
    Export(1, R.string.export_data),
    Import(1, R.string.import_preview),
    Flighty(1, R.string.flighty_settings_entry),
    Faq(1, R.string.faq),
    Feedback(1, R.string.send_feedback),
    About(1, R.string.about),
    Privacy(1, R.string.privacy_policy),
    Sources(2, R.string.acknowledgements_sources),
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AppSettingsPage(state: AppState, onBack: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var section by rememberSaveable { mutableStateOf(SettingsSection.Main) }
    var includePhoto by rememberSaveable { mutableStateOf(true) }
    var includeAttachments by rememberSaveable { mutableStateOf(true) }
    var includeFriends by rememberSaveable { mutableStateOf(false) }
    var includeIdentity by rememberSaveable { mutableStateOf(false) }
    var importUri by rememberSaveable { mutableStateOf<String?>(null) }
    var document by remember { mutableStateOf<BackupDocument?>(null) }
    var plan by remember { mutableStateOf<RestorePlan?>(null) }
    var replacing by rememberSaveable { mutableStateOf(false) }
    var confirm by rememberSaveable { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }
    var result by rememberSaveable { mutableStateOf<String?>(null) }
    var identityAvailable by rememberSaveable { mutableStateOf(false) }

    LaunchedEffect(section) {
        if (section == SettingsSection.Export) {
            identityAvailable = try {
                withContext(Dispatchers.IO) { SharingIdentity.current(context) != null }
            } catch (cancelled: CancellationException) {
                throw cancelled
            } catch (failure: Exception) {
                state.reportError(R.string.identity_access_error, failure)
                false
            }
        }
    }

    fun releaseImportPermission(uriString: String?) {
        if (uriString == null) return
        try {
            context.contentResolver.releasePersistableUriPermission(
                Uri.parse(uriString),
                Intent.FLAG_GRANT_READ_URI_PERMISSION,
            )
        } catch (failure: SecurityException) {
            Log.w("Backup", "Cannot release persistable URI permission", failure)
        }
    }

    fun clearImport() {
        releaseImportPermission(importUri)
        importUri = null
        document = null
        plan = null
        state.cachedBackupImport = null
    }

    val back = {
        if (!busy) when (section) {
            SettingsSection.Main -> onBack()
            SettingsSection.Sources -> section = SettingsSection.About
            SettingsSection.Import -> { clearImport(); section = SettingsSection.Main }
            else -> section = SettingsSection.Main
        }
    }
    BackHandler(onBack = back)
    val exportResultText = stringResource(R.string.backup_exported)
    val skipText = stringResource(R.string.backup_skipped)
    val restoreResultText = stringResource(R.string.backup_restored)
    val openLink: (String) -> Unit = { url ->
        try { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
        catch (failure: ActivityNotFoundException) { state.reportError(R.string.browser_unavailable, failure) }
    }
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) {
            busy = true
            scope.launch {
                try {
                    val skipped = withContext(NonCancellable + Dispatchers.IO) {
                        val (bytes, skipped) = UserDataBackup.export(
                            context, state.data, state.profile,
                            includePhoto, includeAttachments, includeFriends, includeIdentity,
                        )
                        context.contentResolver.openOutputStream(uri, "wt")?.use { it.write(bytes) }
                            ?: throw IOException("Cannot write backup")
                        skipped
                    }
                    result = "$exportResultText\n$skipText: $skipped"
                    section = SettingsSection.Main
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (failure: Exception) {
                    state.reportError(R.string.backup_export_error, failure)
                } finally {
                    busy = false
                }
            }
        }
    }
    val import = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            releaseImportPermission(importUri)
            try { context.contentResolver.takePersistableUriPermission(uri, Intent.FLAG_GRANT_READ_URI_PERMISSION) }
            catch (failure: SecurityException) { Log.w("Backup", "Provider did not grant persistent read permission", failure) }
            importUri = uri.toString()
            result = null
            plan = null
            document = null
            replacing = false
        }
    }
    LaunchedEffect(importUri) {
        val uri = importUri ?: return@LaunchedEffect
        val cached = state.cachedBackupImport?.takeIf { it.first == uri }?.second
        if (cached != null) {
            document = cached
            section = SettingsSection.Import
            return@LaunchedEffect
        }
        busy = true
        try {
            val decoded = withContext(Dispatchers.IO) {
                context.contentResolver.openInputStream(Uri.parse(uri))?.use(UserDataBackup::decode)
                    ?: throw IOException("Cannot read backup")
            }
            state.cachedBackupImport = uri to decoded
            document = decoded
            section = SettingsSection.Import
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            state.reportError(R.string.backup_import_error, failure)
            releaseImportPermission(uri)
            importUri = null
        } finally {
            busy = false
        }
    }
    LaunchedEffect(document, replacing) {
        val backup = document ?: return@LaunchedEffect
        busy = true
        try {
            plan = withContext(Dispatchers.IO) {
                UserDataBackup.plan(
                    context, backup, state.data, state.profile,
                    replacing, state.friendStore.friends,
                )
            }
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (failure: Exception) {
            state.reportError(R.string.backup_import_error, failure)
            clearImport()
            section = SettingsSection.Main
        } finally {
            busy = false
        }
    }
    val scrollBehavior = TopAppBarDefaults.exitUntilCollapsedScrollBehavior()
    Scaffold(
        Modifier.nestedScroll(scrollBehavior.nestedScrollConnection).testTag("page-settings"),
        containerColor = MaterialTheme.colorScheme.surfaceContainer,
        topBar = {
            LargeTopAppBar(
                title = {
                    AnimatedContent(
                        section.title,
                        transitionSpec = { fadeIn(tween(200)) togetherWith fadeOut(tween(120)) },
                        label = "settings-title",
                    ) { Text(stringResource(it), maxLines = 1, overflow = TextOverflow.Ellipsis) }
                },
                navigationIcon = {
                    IconButton(onClick = back, enabled = !busy, modifier = Modifier.testTag("page-back")) {
                        Icon(
                            painterResource(if (section == SettingsSection.Main) R.drawable.ic_close else R.drawable.ic_arrow_back),
                            stringResource(if (section == SettingsSection.Main) R.string.close else R.string.back),
                        )
                    }
                },
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = MaterialTheme.colorScheme.surfaceContainer,
                    scrolledContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                ),
                scrollBehavior = scrollBehavior,
            )
        },
    ) { padding ->
        AnimatedContent(
            targetState = section,
            modifier = Modifier.padding(padding).fillMaxSize(),
            transitionSpec = {
                val direction = if (targetState.depth >= initialState.depth) 1 else -1
                (slideInHorizontally(tween(260, easing = EmphasizedDecelerateEasing)) { direction * it / 5 } +
                    fadeIn(tween(180, delayMillis = 60, easing = LinearOutSlowInEasing))) togetherWith
                    (slideOutHorizontally(tween(260, easing = EmphasizedDecelerateEasing)) { -direction * it / 5 } +
                        fadeOut(tween(90, easing = FastOutLinearInEasing)))
            },
            label = "settings-section",
        ) { current ->
            Column(
                Modifier.fillMaxSize()
                    .wrapContentWidth()
                    .widthIn(max = FormContentWidth)
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 16.dp)
                    .padding(bottom = 32.dp),
                verticalArrangement = Arrangement.spacedBy(24.dp),
            ) {
                when (current) {
                    SettingsSection.Main -> MainSettings(
                        state, busy = busy, reading = importUri != null && document == null, result = result,
                        onNavigate = { section = it },
                        onImport = { import.launch(arrayOf("application/json", "text/plain", "application/octet-stream")) },
                    )
                    SettingsSection.Sharing -> SharingSettings(state)
                    SettingsSection.Flighty -> FlightyGuide(state) { section = SettingsSection.Main }
                    SettingsSection.Export -> ExportSettings(
                        state, busy, identityAvailable,
                        includePhoto, { includePhoto = it }, includeAttachments, { includeAttachments = it },
                        includeFriends, { includeFriends = it }, includeIdentity, { includeIdentity = it },
                        onExport = { export.launch("wherecanigo-backup-${LocalDate.now()}.json") },
                    )
                    SettingsSection.Import -> ImportSettings(
                        plan, busy, replacing, skipText,
                        onReplacing = { if (it != replacing) { replacing = it; plan = null } },
                        onRestore = { confirm = true },
                    )
                    SettingsSection.Faq -> FaqSettings(onFeedback = { section = SettingsSection.Feedback })
                    SettingsSection.Feedback -> FeedbackSettings(openLink)
                    SettingsSection.About -> AboutSettings(openLink, onSources = { section = SettingsSection.Sources })
                    SettingsSection.Privacy -> PrivacySettings()
                    SettingsSection.Sources -> SourcesSettings(openLink)
                }
            }
        }
    }
    if (confirm) AlertDialog(
        onDismissRequest = { if (!busy) confirm = false },
        icon = { AppIcon(R.drawable.ic_download) },
        title = { Text(stringResource(R.string.restore_data)) },
        text = { Text(stringResource(if (replacing) R.string.replace_confirm else R.string.merge_confirm)) },
        confirmButton = {
            TextButton(
                enabled = !busy,
                onClick = {
                    val ready = plan ?: return@TextButton
                    busy = true
                    scope.launch {
                        try {
                            val success = UserDataBackup.restoreAsync(context, state, ready)
                            if (success) {
                                result = "$restoreResultText\n$skipText: ${ready.skippedMedia + ready.skippedRecords}"
                                clearImport()
                                confirm = false
                                section = SettingsSection.Main
                            }
                        } catch (cancelled: CancellationException) {
                            throw cancelled
                        } catch (failure: Exception) {
                            val cause = UserDataBackup.applyRestoreFailureOnMain(state, failure)
                            state.reportError(R.string.backup_import_error, cause)
                        } finally {
                            busy = false
                        }
                    }
                },
            ) { Text(stringResource(R.string.restore_data)) }
        },
        dismissButton = {
            TextButton(enabled = !busy, onClick = { confirm = false }) { Text(stringResource(R.string.cancel)) }
        },
    )
}

@Composable
private fun MainSettings(
    state: AppState,
    busy: Boolean,
    reading: Boolean,
    result: String?,
    onNavigate: (SettingsSection) -> Unit,
    onImport: () -> Unit,
) {
    val context = LocalContext.current
    SettingsGroup(stringResource(R.string.general)) {
        var menu by remember { mutableStateOf(false) }
        SettingsRow(
            R.drawable.ic_search, stringResource(R.string.search_engine), groupedShape(0, 1),
            tag = "settings-search-engine", enabled = !busy, onClick = { menu = true },
            trailing = {
                Box {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            state.searchEngine.displayName,
                            style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.primary,
                            fontWeight = FontWeight.Medium,
                        )
                        AppIcon(R.drawable.ic_dropdown, Modifier.size(20.dp), tint = MaterialTheme.colorScheme.primary)
                    }
                    AppDropdownMenu(expanded = menu, onDismissRequest = { menu = false }) {
                        SearchEngine.entries.forEach { engine ->
                            SelectableMenuItem(
                                text = engine.displayName,
                                selected = state.searchEngine == engine,
                                onClick = { state.chooseSearchEngine(engine); menu = false },
                                modifier = Modifier.testTag("search-engine-${engine.name}"),
                            )
                        }
                    }
                }
            },
        )
    }
    SettingsGroup(stringResource(R.string.friends), footer = stringResource(R.string.sharing_footer)) {
        SettingsRow(
            R.drawable.ic_group, stringResource(R.string.sharing), groupedShape(0, 1),
            tag = "settings-sharing", enabled = !busy, chevron = true,
        ) { onNavigate(SettingsSection.Sharing) }
    }
    SettingsGroup(stringResource(R.string.manage_data), footer = result, footerTag = "backup-result") {
        SettingsRow(
            R.drawable.ic_upload, stringResource(R.string.export_data), groupedShape(0, 3),
            tag = "settings-backup", enabled = !busy && !state.profileLoadFailed, chevron = true,
        ) { onNavigate(SettingsSection.Export) }
        SettingsRow(
            R.drawable.ic_download, stringResource(R.string.import_data), groupedShape(1, 3),
            tag = "backup-import", enabled = !busy && !state.profileLoadFailed, onClick = onImport,
            trailing = if (reading) ({ CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp) }) else null,
        )
        SettingsRow(
            R.drawable.ic_send, stringResource(R.string.flighty_settings_entry), groupedShape(2, 3),
            tag = "settings-flighty", enabled = !busy, chevron = true,
        ) { onNavigate(SettingsSection.Flighty) }
    }
    SettingsGroup(stringResource(R.string.support)) {
        SettingsRow(
            R.drawable.ic_help, stringResource(R.string.faq), groupedShape(0, 2),
            tag = "settings-faq", enabled = !busy, chevron = true,
        ) { onNavigate(SettingsSection.Faq) }
        SettingsRow(
            R.drawable.ic_send, stringResource(R.string.send_feedback), groupedShape(1, 2),
            tag = "settings-feedback", enabled = !busy, chevron = true,
        ) { onNavigate(SettingsSection.Feedback) }
    }
    val info = remember { context.packageManager.getPackageInfo(context.packageName, 0) }
    Column {
        SettingsGroup(stringResource(R.string.about)) {
            SettingsRow(
                R.drawable.ic_info, stringResource(R.string.about), groupedShape(0, 2),
                tag = "settings-about", enabled = !busy, chevron = true,
            ) { onNavigate(SettingsSection.About) }
            SettingsRow(
                R.drawable.ic_shield, stringResource(R.string.privacy_policy), groupedShape(1, 2),
                tag = "settings-privacy", enabled = !busy, chevron = true,
            ) { onNavigate(SettingsSection.Privacy) }
        }
        Column(
            Modifier.fillMaxWidth().padding(top = 16.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            FooterText(stringResource(R.string.version_build, info.versionName.orEmpty(), info.longVersionCode), center = true)
            state.bundledUpdatedAt?.let { FooterText(stringResource(R.string.policy_updated, formatUpdatedDate(it)), center = true) }
        }
    }
}
