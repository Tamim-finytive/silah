$services = @(
    "silah-backend",
    "silah-web"
)

Set-Location $PSScriptRoot

if (-not (Test-Path ".env")) {
    Write-Host ".env file not found in $PSScriptRoot. Please create and configure .env first." -ForegroundColor Red
    exit 1
}

$env:BUILDX_NO_DEFAULT_ATTESTATIONS = 1

docker compose version *> $null
$useComposePlugin = ($LASTEXITCODE -eq 0)

Write-Host "Starting sequential Docker build and push for Silah services..." -ForegroundColor Cyan

foreach ($service in $services) {
    Write-Host "Building Docker image for $service..." -ForegroundColor Cyan
    if ($useComposePlugin) {
        docker compose -f docker-compose.yml build --progress=plain $service
    } else {
        docker-compose -f docker-compose.yml build $service
    }

    if ($LASTEXITCODE -ne 0) {
        Write-Host "Failed to build $service. Stopping build process." -ForegroundColor Red
        exit $LASTEXITCODE
    }

    Write-Host "Pushing $service..." -ForegroundColor Green
    if ($useComposePlugin) {
        docker compose -f docker-compose.yml push $service
    } else {
        docker-compose -f docker-compose.yml push $service
    }

    if ($LASTEXITCODE -ne 0) {
        Write-Host "Failed to push $service. Stopping process." -ForegroundColor Red
        exit $LASTEXITCODE
    }
}

Write-Host "All services built and pushed successfully!" -ForegroundColor Green
