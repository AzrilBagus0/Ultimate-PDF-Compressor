package com.azril.ultimatepdfcompressor

import android.net.Uri
import android.os.Bundle
import android.view.Gravity
import android.view.ViewGroup
import android.widget.Button
import android.widget.LinearLayout
import android.widget.TextView
import androidx.activity.ComponentActivity
import androidx.activity.result.contract.ActivityResultContracts
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

class MainActivity : ComponentActivity() {
    private var selectedPdf: Uri? = null
    private lateinit var status: TextView
    private lateinit var compressButton: Button
    private val executor = Executors.newSingleThreadExecutor()
    private var pendingOutput: File? = null
    private var pendingReport: String = ""

    private val openPdf = registerForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            selectedPdf = uri
            status.text = "PDF selected. Ready to check for the bundled qpdf engine."
            compressButton.isEnabled = true
        }
    }

    private val savePdf = registerForActivityResult(ActivityResultContracts.CreateDocument("application/pdf")) { target ->
        val file = pendingOutput
        if (target != null && file != null && file.exists()) {
            try {
                contentResolver.openOutputStream(target, "w").use { out ->
                    requireNotNull(out)
                    file.inputStream().use { input -> input.copyTo(out, 1024 * 1024) }
                    out.flush()
                }
                status.text = "$pendingReport\n\nSaved successfully."
            } catch (e: Exception) {
                status.text = "Could not save output: ${e.message}"
            }
        }
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val pad = (20 * resources.displayMetrics.density).toInt()
        val layout = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(pad, pad, pad, pad)
            gravity = Gravity.CENTER_HORIZONTAL
        }
        val title = TextView(this).apply { text = "Ultimate PDF Compressor"; textSize = 24f }
        val intro = TextView(this).apply {
            text = "Offline • mixed PDFs • strict image-preservation workflow"
            textSize = 14f
            setPadding(0, pad / 2, 0, pad)
        }
        status = TextView(this).apply {
            text = "Choose a PDF. Compression is enabled only when a compatible qpdf binary is bundled."
            textSize = 15f
            setPadding(0, pad, 0, pad)
        }
        val choose = Button(this).apply {
            text = "Choose PDF"
            setOnClickListener { openPdf.launch(arrayOf("application/pdf")) }
        }
        compressButton = Button(this).apply {
            text = "Compress losslessly"
            isEnabled = false
            setOnClickListener { startCompression() }
        }
        val note = TextView(this).apply {
            text = "No downsampling or JPEG conversion is used. The app never overwrites your original. If qpdf is not bundled for this device's CPU architecture, the app reports that instead of pretending to compress."
            textSize = 13f
            setPadding(0, pad, 0, 0)
        }
        listOf(title, intro, choose, compressButton, status, note).forEach {
            layout.addView(it, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
        setContentView(layout)
    }

    private fun startCompression() {
        val uri = selectedPdf ?: return
        compressButton.isEnabled = false
        status.text = "Preparing private working copy…"
        executor.execute {
            try {
                val input = File(cacheDir, "source-${System.currentTimeMillis()}.pdf")
                contentResolver.openInputStream(uri).use { src ->
                    requireNotNull(src)
                    input.outputStream().use { dst -> src.copyTo(dst, 1024 * 1024) }
                }
                val arch = when (android.os.Build.SUPPORTED_ABIS.firstOrNull()) {
                    "arm64-v8a" -> "arm64-v8a"
                    "armeabi-v7a" -> "armeabi-v7a"
                    "x86_64" -> "x86_64"
                    else -> "unsupported"
                }
                val binary = File(filesDir, "bin/$arch/qpdf")
                if (!binary.exists()) {
                    try {
                        val assetPath = "qpdf/$arch/qpdf"
                        assets.open(assetPath).use { source ->
                            binary.parentFile?.mkdirs()
                            binary.outputStream().use { destination -> source.copyTo(destination, 256 * 1024) }
                        }
                        binary.setExecutable(true, true)
                    } catch (_: Exception) {
                        input.delete()
                        runOnUiThread {
                            status.text = "qpdf engine is not installed for $arch.\\n\\nAdd a legally built Android qpdf executable at app/src/main/assets/qpdf/$arch/qpdf, rebuild, and try again."
                            compressButton.isEnabled = true
                        }
                        return@execute
                    }
                }
                binary.setExecutable(true, true)
                val output = File(cacheDir, "optimized-${System.currentTimeMillis()}.pdf")
                val process = ProcessBuilder(
                    binary.absolutePath,
                    "--object-streams=generate",
                    "--compress-streams=y",
                    "--decode-level=generalized",
                    "--recompress-flate",
                    "--compression-level=9",
                    input.absolutePath,
                    output.absolutePath
                ).redirectErrorStream(true).start()
                val log = process.inputStream.bufferedReader().use { it.readText() }
                val exit = process.waitFor()
                if (exit != 0 || !output.exists() || output.length() == 0L) {
                    output.delete()
                    throw IllegalStateException("qpdf failed (exit $exit): $log")
                }
                val check = ProcessBuilder(binary.absolutePath, "--check", output.absolutePath)
                    .redirectErrorStream(true).start()
                val checkLog = check.inputStream.bufferedReader().use { it.readText() }
                val checkExit = check.waitFor()
                if (checkExit != 0) {
                    output.delete()
                    throw IllegalStateException("Output PDF validation failed: $checkLog")
                }
                val before = input.length()
                val after = output.length()
                val saved = before - after
                pendingOutput = output
                pendingReport = "Optimization and qpdf structural check completed.\\nOriginal: ${formatBytes(before)}\\nOutput: ${formatBytes(after)}\\n${if (saved > 0) "Reduced by ${formatBytes(saved)} (${saved * 100 / before}%)." else "No size reduction; output is not smaller."}\\n\\nNote: qpdf check validates PDF structure, not decoded image pixel identity. Review images before relying on this as a strict forensic guarantee."
                input.delete()
                runOnUiThread {
                    status.text = pendingReport
                    compressButton.isEnabled = true
                    savePdf.launch("optimized.pdf")
                }
            } catch (e: Exception) {
                runOnUiThread {
                    status.text = "Compression failed safely. Original was not changed.\\n${e.message}"
                    compressButton.isEnabled = true
                }
            }
        }
    }

    private fun formatBytes(bytes: Long): String {
        if (bytes < 1024) return "$bytes B"
        val kb = bytes / 1024.0
        if (kb < 1024) return String.format("%.2f KB", kb)
        return String.format("%.2f MB", kb / 1024.0)
    }

    override fun onDestroy() {
        executor.shutdown()
        super.onDestroy()
    }
}
