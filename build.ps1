# Build script for Tournament Manager plugin
# Use a bundled JDK 25 if JAVA_HOME is not already set (e.g., in CI)
if (-not $env:JAVA_HOME) {
    $candidates = @(
        (Join-Path $PSScriptRoot "jdk25"),
        (Join-Path (Split-Path $PSScriptRoot -Parent) "jdk25")
    )
    foreach ($candidate in $candidates) {
        if (Test-Path (Join-Path $candidate "bin\java.exe")) {
            $env:JAVA_HOME = (Resolve-Path $candidate).Path
            break
        }
    }
    if (-not $env:JAVA_HOME) {
        Write-Host "JAVA_HOME is not set and no bundled jdk25 folder was found next to this script." -ForegroundColor Red
        Write-Host "Install JDK 21+ and set JAVA_HOME, or place a JDK in '$(Join-Path $PSScriptRoot 'jdk25')'." -ForegroundColor Red
        exit 1
    }
}

$mvnArgs = @("clean", "package")

# Suppress download progress bars in CI (GitHub Actions)
if ($env:CI) {
    $mvnArgs += "--no-transfer-progress"
}

# Force delete target folder locally to avoid locked file issues
if (-not $env:CI) {
    Remove-Item -Path "target" -Recurse -Force -ErrorAction SilentlyContinue
}

mvn $mvnArgs

if ($LASTEXITCODE -ne 0) {
    Write-Host "`nBuild failed!" -ForegroundColor Red
    exit $LASTEXITCODE
}

# ---- Post-build cleanup ----
# Maven shade (configured to replace the original artifact by default) leaves behind
# the unshaded "original-*.jar". We just delete that, then ensure only the canonical
# artifactId-version.jar (the shaded final) remains. The script is a no-op if shade
# is not configured.
[xml]$pom = Get-Content -Path "pom.xml" -Raw
$version = $pom.project.version
$artifactId = $pom.project.artifactId
$finalName = "$artifactId-$version.jar"

# Remove the unshaded leftover that maven-shade-plugin creates
Get-ChildItem -Path "target" -Filter "original-*.jar" -ErrorAction SilentlyContinue | ForEach-Object {
    Remove-Item -Path $_.FullName -Force
}

# Remove any leftover *-shaded.jar (in case shade was configured to keep both)
Get-ChildItem -Path "target" -Filter "*-shaded.jar" -ErrorAction SilentlyContinue | ForEach-Object {
    Remove-Item -Path $_.FullName -Force
}

# If only the *-shaded.jar exists (shade configured NOT to replace), rename it
if (-not (Test-Path "target/$finalName") -and (Test-Path "target/$artifactId-$version-shaded.jar")) {
    Rename-Item -Path "target/$artifactId-$version-shaded.jar" -NewName $finalName
}

if (Test-Path "target/$finalName") {
    Write-Host "`nFinal JAR: target/$finalName" -ForegroundColor Cyan
    Write-Host "Build successful!" -ForegroundColor Green
    exit 0
} else {
    Write-Host "`nBuild succeeded but final JAR was not found!" -ForegroundColor Red
    exit 1
}