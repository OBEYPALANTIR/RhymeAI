package com.rhymeai.app.ui.navigation

import androidx.activity.compose.BackHandler
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.navigation.NavHostController
import androidx.navigation.compose.NavHost
import androidx.navigation.compose.composable
import com.rhymeai.app.MainViewModel
import com.rhymeai.app.ui.components.ProjectsDrawer
import com.rhymeai.app.ui.screens.EditorScreen
import com.rhymeai.app.ui.theme.DesignTokens
import com.rhymeai.app.ui.theme.LocalAnimationsEnabled

object Routes {
    const val WELCOME = "welcome"
    const val EDITOR = "editor"
}

@Composable
fun RhymeNavGraph(
    navController: NavHostController,
    viewModel: MainViewModel,
    startDestination: String = Routes.WELCOME,
    modifier: Modifier = Modifier,
    recordingBarSpace: Dp = 0.dp
) {
    // Song Library and editor cross-fade in place on the page tier; nothing travels.
    val pageFade = tween<Float>(
        if (LocalAnimationsEnabled.current) DesignTokens.Motion.pageFadeMillis else 0,
        easing = DesignTokens.Motion.standardEasing
    )
    val latestRecordingBarSpace by rememberUpdatedState(recordingBarSpace)
    NavHost(
        navController = navController,
        startDestination = startDestination,
        modifier = modifier,
        enterTransition = { fadeIn(pageFade) },
        exitTransition = { fadeOut(pageFade) },
        popEnterTransition = { fadeIn(pageFade) },
        popExitTransition = { fadeOut(pageFade) }
    ) {
        composable(Routes.WELCOME) {
            SongLibraryDestination(viewModel, navController, inEditor = false, recordingBarSpace = latestRecordingBarSpace)
        }
        composable(Routes.EDITOR) {
            val navigateToWelcome = {
                viewModel.goToStartMenu {
                    navController.navigate(Routes.WELCOME) { popUpTo(navController.graph.id) { inclusive = true } }
                }
            }

            BackHandler(onBack = navigateToWelcome)
            EditorScreen(
                viewModel = viewModel,
                onNavigateToStart = navigateToWelcome
            )
        }
    }
}

internal fun NavHostController.openSongEditor() {
    if (currentDestination?.route == Routes.EDITOR) return
    navigate(Routes.EDITOR) {
        launchSingleTop = true
        popUpTo(Routes.WELCOME) { inclusive = true }
    }
}

@Composable
internal fun SongLibraryDestination(
    viewModel: MainViewModel,
    navController: NavHostController,
    inEditor: Boolean,
    recordingBarSpace: Dp = 0.dp
) {
    val openEditor = navController::openSongEditor
    ProjectsDrawer(
        projects = viewModel.projects,
        trashedProjects = viewModel.trashedProjects,
        currentProjectId = viewModel.currentProjectId.takeIf { inEditor },
        onLoadProject = { project -> viewModel.loadProject(project, onReady = openEditor) },
        onNewProject = { viewModel.newProject(onReady = openEditor) },
        onDeleteProject = { id, onCommitted -> viewModel.moveProjectToTrash(id, onCommitted) },
        onRestoreProject = { id, onCommitted -> viewModel.restoreTrashedProject(id, onCommitted) },
        onPermanentlyDeleteProject = { viewModel.permanentlyDeleteTrashedProject(it) },
        onPurgeExpiredTrash = { viewModel.purgeExpiredTrashedProjects() },
        onRecordingPurgeIncomplete = viewModel::reportRecordingPurgeFailure,
        onImportProject = { project -> viewModel.importProject(project, onReady = openEditor) },
        onDismiss = if (inEditor) ({ viewModel.showProjectsDialog = false }) else null,
        onOpenSettings = if (inEditor) null else ({ viewModel.showSettingsDialog = true }),
        service = viewModel.voiceMemoService,
        oneLiners = viewModel.oneLiners,
        trashedOneLiners = viewModel.trashedOneLiners,
        onOpenOneLiners = {
            viewModel.oneLinersOpenedFromDrawer = inEditor
            viewModel.requestOneLinerAction(OneLinerAction.OPEN)
        },
        onRestoreOneLiner = viewModel::restoreOneLiner,
        onDeleteOneLinerForever = viewModel::permanentlyDeleteOneLiner,
        onOpenTemplates = { viewModel.showTemplatesDialog = true },
        onMoveProjectsToTrash = viewModel::moveProjectsToTrash,
        onRestoreProjects = viewModel::restoreTrashedProjects,
        onRenameProject = viewModel::renameSong,
        onSetNoteColor = viewModel::setSongNoteColor,
        onSetTag = viewModel::setTagOnSongs,
        recordingBarSpace = recordingBarSpace,
        dominantHand = viewModel.dominantHand
    )
}
