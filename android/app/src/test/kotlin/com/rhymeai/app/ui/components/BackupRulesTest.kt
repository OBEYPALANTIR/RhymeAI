package com.rhymeai.app.ui.components

import org.junit.Assert.assertTrue
import org.junit.Test
import org.w3c.dom.Element
import java.io.File
import javax.xml.parsers.DocumentBuilderFactory

/**
 * Auto Backup stops backing up the whole app once its data passes the 25 MB cloud quota, so a
 * downloaded multi-GB Gemma model left in the backup would silently end the cloud backup of
 * every song. Every catalog model file must be excluded from cloud backup on both rule sets.
 */
class BackupRulesTest {
    private val modelFiles = GEMMA_DOWNLOADS.map { it.fileName } + "local_model.gguf"

    private fun excludedFiles(parent: Element): Set<String> {
        val excludes = parent.getElementsByTagName("exclude")
        return (0 until excludes.length)
            .map { excludes.item(it) as Element }
            .filter { it.getAttribute("domain") == "file" }
            .map { it.getAttribute("path") }
            .toSet()
    }

    private fun parse(name: String): Element =
        DocumentBuilderFactory.newInstance().newDocumentBuilder()
            .parse(File("src/main/res/xml/$name")).documentElement

    @Test
    fun cloudBackupExcludesEveryCatalogModel() {
        val cloud = parse("backup_rules.xml").getElementsByTagName("cloud-backup").item(0) as Element
        val excluded = excludedFiles(cloud)
        for (file in modelFiles) assertTrue("cloud-backup must exclude $file", file in excluded)
    }

    @Test
    fun legacyBackupExcludesEveryCatalogModel() {
        val excluded = excludedFiles(parse("backup_rules_legacy.xml"))
        for (file in modelFiles) assertTrue("full-backup-content must exclude $file", file in excluded)
    }

    @Test
    fun secureKeysStayExcludedEverywhere() {
        val rules = parse("backup_rules.xml")
        for (tag in listOf("cloud-backup", "device-transfer")) {
            val section = rules.getElementsByTagName(tag).item(0) as Element
            val excludes = section.getElementsByTagName("exclude")
            val keys = (0 until excludes.length).map { excludes.item(it) as Element }
                .any { it.getAttribute("domain") == "sharedpref" && it.getAttribute("path") == "rhymeai_secure_keys.xml" }
            assertTrue("$tag must exclude the encrypted key prefs", keys)
        }
    }
}
