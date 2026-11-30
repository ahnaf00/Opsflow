# D4-02.4 Release digest check: the image running in DEV is the image in ECR is the image running in PROD.
# Build once, promote everywhere (Handbook 3.4, DR-2). Run on the LAPTOP from the repo folder, on the office network:
#   powershell -ExecutionPolicy Bypass -File scripts\release\digest-check.ps1 -Tag 1.0.0-abc1234 -Release v1.0.0
# Needs: AWS CLI profile "personal", terraform outputs, the DEV VM running (vagrant), your PROD SSH key.
#
# What is compared, per image (backend, frontend):
#   1. Config digest (= image ID): DEV K3s image ID  ==  ECR manifest config digest  ==  PROD K3s image ID.
#      DEV loads images with "docker save | ctr import" (scripts/dev/load-images.sh), so DEV has no ECR
#      digest of its own; the config digest is the same value everywhere the image is identical.
#   2. Registry digest: ECR imageDigest  ==  the digest the PROD pods pulled (pod imageID).
#   3. DEV and PROD deployments both run the given tag.
# Writes the result to docs/releases/<release>-digest-check.md and exits 1 on any mismatch.
param(
  [Parameter(Mandatory = $true)][string]$Tag,
  [string]$Release = "v1.0.0",
  [string]$AwsProfile = "personal",
  [string]$Region = "ap-southeast-2",
  [string]$KeyPath = "$HOME\.ssh\opsflow-practice"
)
$ErrorActionPreference = "Stop"
Set-Location (Resolve-Path "$PSScriptRoot\..\..")

function Invoke-Native([scriptblock]$Cmd, [string]$What) {
  $out = & $Cmd
  if ($LASTEXITCODE -ne 0) { throw "$What failed (exit $LASTEXITCODE)" }
  return ($out | Out-String).Trim()
}

$ip = Invoke-Native { terraform -chdir=terraform output -raw node_public_ip } "terraform output"
$ssh = @("-i", $KeyPath, "-o", "BatchMode=yes", "ubuntu@$ip")

# Images present in each cluster, full IDs: columns IMAGE TAG IMAGE-ID SIZE
$devImages  = Invoke-Native { vagrant ssh -c "sudo k3s crictl images --no-trunc" } "DEV crictl images"
$prodImages = Invoke-Native { ssh @ssh "sudo k3s crictl images --no-trunc" } "PROD crictl images"
$cols = "NAME:.metadata.name,IMAGE:.spec.template.spec.containers[0].image"
$devDeploy  = Invoke-Native { vagrant ssh -c "kubectl -n opsflow-dev get deploy -o custom-columns=$cols --no-headers" } "DEV deployments"
$prodDeploy = Invoke-Native { ssh @ssh "sudo k3s kubectl -n opsflow-prod get deploy -o custom-columns=$cols --no-headers" } "PROD deployments"
$prodPods   = Invoke-Native { ssh @ssh "sudo k3s kubectl -n opsflow-prod get pods -o custom-columns=POD:.metadata.name,IMAGE_ID:.status.containerStatuses[0].imageID --no-headers" } "PROD pods"

function Get-ImageId([string]$List, [string]$Repo, [string]$T) {
  foreach ($line in ($List -split "`n")) {
    $f = $line.Trim() -split "\s+"
    if ($f.Count -ge 3 -and $f[0] -match "(^|/)$([regex]::Escape($Repo))$" -and $f[1] -eq $T) { return $f[2] }
  }
  return "(not found)"
}

$rows = @(); $ok = $true
foreach ($comp in "backend", "frontend") {
  $repo = "opsflow-ahnaf-$comp"
  $ecrDigest = Invoke-Native { aws ecr describe-images --repository-name $repo --image-ids imageTag=$Tag --query "imageDetails[0].imageDigest" --output text --profile $AwsProfile --region $Region } "ECR describe-images $repo"
  $manifest  = Invoke-Native { aws ecr batch-get-image --repository-name $repo --image-ids imageTag=$Tag --query "images[0].imageManifest" --output text --profile $AwsProfile --region $Region } "ECR batch-get-image $repo" | ConvertFrom-Json
  if ($manifest.config) { $ecrConfig = $manifest.config.digest } else { $ecrConfig = "(manifest is an index: check by hand)" }

  $devId  = Get-ImageId $devImages  "opsflow-$comp" $Tag
  $prodId = Get-ImageId $prodImages $repo $Tag
  $prodPulled = (($prodPods -split "`n") | Where-Object { $_ -match "opsflow-$comp" } | ForEach-Object { ($_.Trim() -split "\s+")[1] -replace '^.*@', '' } | Sort-Object -Unique) -join ", "
  $devRuns  = [bool](($devDeploy  -split "`n") | Where-Object { $_ -match "opsflow-$comp\s+\S+:$([regex]::Escape($Tag))$" })
  $prodRuns = [bool](($prodDeploy -split "`n") | Where-Object { $_ -match "opsflow-$comp\s+\S+:$([regex]::Escape($Tag))$" })

  $configMatch = ($devId -eq $ecrConfig) -and ($prodId -eq $ecrConfig)
  $pullMatch   = ($prodPulled -eq $ecrDigest)
  $pass = $configMatch -and $pullMatch -and $devRuns -and $prodRuns
  if (-not $pass) { $ok = $false }
  $rows += [pscustomobject]@{
    Image = $comp; EcrDigest = $ecrDigest; ProdPulled = $prodPulled
    EcrConfig = $ecrConfig; DevId = $devId; ProdId = $prodId
    DevRunsTag = $devRuns; ProdRunsTag = $prodRuns; Result = $(if ($pass) { "PASS" } else { "FAIL" })
  }
}

$now = Get-Date -Format "yyyy-MM-dd HH:mm"
$md = @("# $Release digest check", "", "Tag ``$Tag`` · checked $now · PROD $ip · ``scripts/release/digest-check.ps1``", "")
foreach ($r in $rows) {
  $md += "## $($r.Image): $($r.Result)", "",
         "| Check | DEV | ECR | PROD |", "|---|---|---|---|",
         "| Runs tag ``$Tag`` | $($r.DevRunsTag) | - | $($r.ProdRunsTag) |",
         "| Config digest (image ID) | ``$($r.DevId)`` | ``$($r.EcrConfig)`` | ``$($r.ProdId)`` |",
         "| Registry digest | (imported, n/a) | ``$($r.EcrDigest)`` | ``$($r.ProdPulled)`` (pods) |", ""
}
$md += "**Overall: $(if ($ok) { 'PASS: DEV, ECR and PROD run the same images' } else { 'FAIL: see the rows above' })**"

New-Item -ItemType Directory -Force docs\releases | Out-Null
$outFile = "docs\releases\$Release-digest-check.md"
$md -join "`n" | Out-File -Encoding utf8 $outFile
$md -join "`n"
"`nSaved to $outFile"
if (-not $ok) { exit 1 }
