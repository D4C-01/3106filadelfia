# ============================================================
#  GENERAR IPA DE FILADELFIA - Un solo clic
#  Solo ejecutá este archivo y pegá tu token de GitHub.
# ============================================================

$ErrorActionPreference = "Stop"
$projectDir = $PSScriptRoot
Set-Location $projectDir

Write-Host "==============================================" -ForegroundColor Cyan
Write-Host "  GENERAR IPA DE FILADELFIA (GitHub Actions)" -ForegroundColor Cyan
Write-Host "==============================================" -ForegroundColor Cyan
Write-Host ""

# --- 1. Pedir datos de GitHub ---
$user = Read-Host "Ingresá tu usuario de GitHub"
if ([string]::IsNullOrWhiteSpace($user)) { Write-Host "Usuario requerido." -ForegroundColor Red; exit 1 }

$tokenSec = Read-Host "Ingresá tu Personal Access Token de GitHub (con permiso 'repo')" -AsSecureString
$token = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($tokenSec))
if ([string]::IsNullOrWhiteSpace($token)) { Write-Host "Token requerido." -ForegroundColor Red; exit 1 }

$repoName = "FILADELFIA"

# --- 2. Verificar git ---
if (!(Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Host "Git no está instalado. Instalalo desde https://git-scm.com y volvé a correr este script." -ForegroundColor Red
    exit 1
}

# --- 3. Crear repositorio en GitHub via API ---
Write-Host "Creando repositorio '$repoName' en GitHub..." -ForegroundColor Yellow
$repoResponse = try {
    Invoke-RestMethod -Uri "https://api.github.com/user/repos" -Method Post `
        -Headers @{ Authorization = "token $token"; Accept = "application/vnd.github+json" } `
        -Body (@{ name = $repoName; private = $true; auto_init = $false } | ConvertTo-Json) `
        -ContentType "application/json" -ErrorAction Stop
} catch {
    if ($_.Exception.Response.StatusCode -eq 422) {
        Write-Host "El repositorio ya existe, se usará el existente." -ForegroundColor Yellow
        Invoke-RestMethod -Uri "https://api.github.com/user/repos/$repoName" -Method Get `
            -Headers @{ Authorization = "token $token"; Accept = "application/vnd.github+json" }
    } else {
        Write-Host "Error creando repositorio: $($_.Exception.Message)" -ForegroundColor Red
        exit 1
    }
}

$repoHtmlUrl = $repoResponse.html_url
Write-Host "Repositorio listo: $repoHtmlUrl" -ForegroundColor Green

# --- 4. Subir código a GitHub ---
Write-Host "Subiendo código..." -ForegroundColor Yellow
git init
git add .
git commit -m "Initial: FILADELFIA iOS app" > $null 2>&1
git branch -M main
git remote add origin "https://$token@github.com/$user/$repoName.git" > $null 2>&1
git push -u origin main -f > $null 2>&1
Write-Host "Código subido." -ForegroundColor Green

# --- 5. Esperar a que el workflow termine ---
Write-Host "Esperando a que GitHub Actions construya el IPA (puede tardar varios minutos)..." -ForegroundColor Yellow

$workflowFile = "build-unsigned-ipa.yml"
$runsUri = "https://api.github.com/repos/$user/$repoName/actions/workflows/$workflowFile/runs?per_page=1&branch=main"

$runId = $null
for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Seconds 10
    $runs = Invoke-RestMethod -Uri $runsUri -Method Get -Headers @{ Authorization = "token $token"; Accept = "application/vnd.github+json" }
    $latest = $runs.workflow_runs[0]
    if ($latest) {
        $runId = $latest.id
        $status = $latest.status
        $conclusion = $latest.conclusion
        Write-Host "Estado del workflow: $status / $conclusion" -ForegroundColor Gray
        if ($status -eq "completed") {
            break
        }
    }
}

if (-not $runId) {
    Write-Host "No se detectó ejecución del workflow. Revisá manualmente: $repoHtmlUrl/actions" -ForegroundColor Red
    exit 1
}

# --- 6. Descargar artefacto ---
Write-Host "Buscando artefacto IPA..." -ForegroundColor Yellow
$artifactsUri = "https://api.github.com/repos/$user/$repoName/actions/runs/$runId/artifacts"
$artifacts = Invoke-RestMethod -Uri $artifactsUri -Method Get -Headers @{ Authorization = "token $token"; Accept = "application/vnd.github+json" }

$ipaArtifact = $artifacts.artifacts | Where-Object { $_.name -eq "3106-unsigned-ipa" }
if (-not $ipaArtifact) {
    Write-Host "No se encontró el artefacto IPA. Revisá: $repoHtmlUrl/actions/runs/$runId" -ForegroundColor Red
    exit 1
}

$downloadUri = $ipaArtifact.archive_download_url
$outputZip = Join-Path $env:USERPROFILE\Desktop "FILADELFIA-IPA.zip"
Invoke-RestMethod -Uri $downloadUri -Method Get -Headers @{ Authorization = "token $token"; Accept = "application/octet-stream" } -OutFile $outputZip

Write-Host ""
Write-Host "==============================================" -ForegroundColor Green
Write-Host "  ¡IPA LISTO!" -ForegroundColor Green
Write-Host "==============================================" -ForegroundColor Green
Write-Host "Archivo: $outputZip"
Write-Host "Acciones: $repoHtmlUrl/actions/runs/$runId"
Write-Host ""
Write-Host "NOTA: El IPA es sin firmar (unsigned). Para instalarlo en iPhone"
Write-Host "usá Sideloadly, AltStore, o firmalo con Xcode y tu Apple ID."
Write-Host ""
