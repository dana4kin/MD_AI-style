param([Parameter(Mandatory)][string]$Root)
$ErrorActionPreference = 'Stop'
$rootPath = (Resolve-Path -LiteralPath $Root).Path
$bin = Join-Path $rootPath 'bin'
foreach ($file in @(
    'bin/MD_AI-style.exe', 'bin/QtWebEngineProcess.exe', 'bin/qt.conf',
    'bin/msvcp140.dll', 'bin/msvcp140_1.dll', 'bin/msvcp140_2.dll',
    'bin/vcruntime140.dll', 'bin/vcruntime140_1.dll',
    'plugins/platforms/qwindows.dll', 'resources/icudtl.dat',
    'resources/qtwebengine_resources.pak', 'translations/qtwebengine_locales/en-US.pak'
)) {
    if (!(Test-Path -LiteralPath (Join-Path $rootPath $file) -PathType Leaf)) {
        throw "Missing package file: $file"
    }
}

# Keep the build machine's Qt installation out of the loader search path.
$start = [System.Diagnostics.ProcessStartInfo]::new("$bin\MD_AI-style.exe")
$start.WorkingDirectory = $rootPath
$start.UseShellExecute = $false
$start.WindowStyle = 'Hidden'
$start.EnvironmentVariables['PATH'] = "$env:SystemRoot\System32;$env:SystemRoot"
foreach ($key in @('QT_PLUGIN_PATH', 'QT_QPA_PLATFORM_PLUGIN_PATH', 'QML2_IMPORT_PATH',
                   'QTWEBENGINEPROCESS_PATH', 'QTWEBENGINE_RESOURCES_PATH', 'QTWEBENGINE_LOCALES_PATH')) {
    $start.EnvironmentVariables.Remove($key)
}
$app = [System.Diagnostics.Process]::Start($start)
try {
    if ($app.WaitForExit(6000)) { throw "Early exit: $($app.ExitCode)" }
    $app.Refresh()
    $modules = $app.Modules | Where-Object ModuleName -Match '^(msvcp140|vcruntime140|Qt6|qwindows).*\.dll$'
    foreach ($module in $modules) {
        if (!$module.FileName.StartsWith("$rootPath\", [StringComparison]::OrdinalIgnoreCase)) {
            throw "External dependency: $($module.FileName)"
        }
    }
    foreach ($name in 'Qt6WebEngineCore.dll', 'qwindows.dll', 'msvcp140.dll', 'vcruntime140.dll') {
        if ($name -notin $modules.ModuleName) { throw "Module not loaded: $name" }
    }
    $children = Get-CimInstance Win32_Process -Filter "ParentProcessId = $($app.Id) AND Name = 'QtWebEngineProcess.exe'"
    if ("$bin\QtWebEngineProcess.exe" -notin $children.ExecutablePath) {
        throw 'Bundled WebEngine process did not start.'
    }
    $modules | Select-Object -ExpandProperty FileName
} finally {
    if ($app -and !$app.HasExited) {
        if (!$app.CloseMainWindow() -or !$app.WaitForExit(3000)) { $app.Kill() }
    }
}
