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
$originalPath = $env:PATH
$app = $null
try {
    $env:PATH = "$env:SystemRoot\System32;$env:SystemRoot"
    $app = Start-Process -FilePath "$bin\MD_AI-style.exe" -WorkingDirectory $rootPath -WindowStyle Hidden -PassThru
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
    $env:PATH = $originalPath
    if ($app -and !$app.HasExited) {
        if (!$app.CloseMainWindow() -or !$app.WaitForExit(3000)) { $app.Kill() }
    }
}
