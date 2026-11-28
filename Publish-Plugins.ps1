#Requires -Version 7.0
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$env:GIT_TERMINAL_PROMPT = '0'
$env:GCM_INTERACTIVE = 'Never'
$repo = 'iRobsie/XIVPluginReleases'
$repoUrl = "https://github.com/$repo"
$api = "https://api.github.com/repos/$repo"
$workspace = Split-Path -Parent $PSScriptRoot
$indexPath = Join-Path $PSScriptRoot 'repo.json'

function Invoke-ReleaseGit {
    git -C $PSScriptRoot @args
    if ($LASTEXITCODE -ne 0) { throw "Git failed running $($args[0])." }
}

function Invoke-GitHub {
    param($Method, $Url, $Body)
    $request = @{ Method = $Method; Uri = $Url; Headers = $headers; TimeoutSec = 60 }
    if ($null -ne $Body) {
        $request.ContentType = 'application/json'
        $request.Body = ConvertTo-Json -InputObject $Body -Compress
    }
    Invoke-RestMethod @request
}

function Get-ZipInventory($Path) {
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        foreach ($entry in ($zip.Entries | Sort-Object FullName)) {
            $stream = $entry.Open()
            try { "$($entry.FullName) $((Get-FileHash -InputStream $stream).Hash)" }
            finally { $stream.Dispose() }
        }
    }
    finally { $zip.Dispose() }
}

function Assert-PublicPackage($Zip, $Name) {
    $metadata = @("$Name.json", "$Name.deps.json")
    $sensitive = '(?i)[a-z]:[\\/]users[\\/]|[a-z]:[\\/][^\x00\r\n]{1,240}\.pdb\b|gh[pousr]_[a-z0-9]{30,}|github_pat_[a-z0-9_]{30,}|sk-(?:proj-)?[a-z0-9_-]{30,}|AKIA[0-9A-Z]{16}|-----BEGIN (?:[A-Z]+ )?PRIVATE KEY-----|https://(?:discord(?:app)?\.com/api/webhooks/\d+/[\w-]+|hooks\.slack\.com/services/[\w/-]+)'
    foreach ($file in $Zip.Entries) {
        $allowed = $file.FullName -in $metadata -or $file.FullName -ceq "$Name.dll" -or
            $file.FullName -ceq 'images/icon.png' -or
            ($Name -eq 'HairEffects' -and $file.FullName -cmatch '^[A-Za-z0-9_.-]+\.dll$')
        if (!$allowed) { throw "Unexpected package entry in $Name." }

        $stream = $file.Open()
        $buffer = [IO.MemoryStream]::new()
        try {
            $stream.CopyTo($buffer)
            $bytes = $buffer.ToArray()
            if ([Text.Encoding]::Latin1.GetString($bytes) -match $sensitive -or
                [Text.Encoding]::Unicode.GetString($bytes) -match $sensitive -or
                ($bytes.Length -gt 1 -and [Text.Encoding]::Unicode.GetString($bytes, 1, $bytes.Length - 1) -match $sensitive)) {
                throw "Potential private path or credential in $Name package entry $($file.FullName)."
            }
        }
        finally {
            $stream.Dispose()
            $buffer.Dispose()
        }
    }
}

if ((Invoke-ReleaseGit remote get-url --push origin) -cne "$repoUrl.git" -or
    (Invoke-ReleaseGit branch --show-current) -cne 'main') {
    throw "Run from the main branch of the $repo distribution checkout."
}
if (Invoke-ReleaseGit status --porcelain --untracked-files=no) {
    throw 'Commit or discard tracked changes in the distribution checkout before publishing.'
}
Invoke-ReleaseGit pull --ff-only

$credential = "protocol=https`nhost=github.com`n`n" | git credential fill
$passwordLine = $credential | Where-Object { $_.StartsWith('password=') } | Select-Object -First 1
if ($LASTEXITCODE -ne 0 -or !$passwordLine) { throw 'GitHub credential unavailable.' }
$headers = @{
    Authorization = 'Bearer ' + $passwordLine.Substring(9)
    Accept = 'application/vnd.github+json'
}
if ((Invoke-GitHub GET 'https://api.github.com/user').login -cne 'iRobsie') {
    throw 'The GitHub credential must belong to iRobsie.'
}

$temp = New-TemporaryFile
$hairZip = "$($temp.FullName).zip"
$remoteZip = "$($temp.FullName).remote.zip"
try {
    $hairOutput = Join-Path $workspace 'HairEffects/src/bin/Release'
    $hairFiles = Get-ChildItem -LiteralPath $hairOutput -File |
        Where-Object { $_.Extension -eq '.dll' -or $_.Name -in 'HairEffects.json', 'HairEffects.deps.json' }
    Compress-Archive -LiteralPath $hairFiles.FullName -DestinationPath $hairZip
    $hairArchive = [IO.Compression.ZipFile]::Open($hairZip, [IO.Compression.ZipArchiveMode]::Update)
    try {
        $hairIcon = Join-Path $hairOutput 'images/icon.png'
        $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($hairArchive, $hairIcon, 'images/icon.png')
    }
    finally { $hairArchive.Dispose() }
    $packages = [ordered]@{
        DCRecovery = Join-Path $workspace 'DCRecoveryDev/Build/DCRecovery/DCRecovery/latest.zip'
        HairEffects = $hairZip
    }
    $current = Get-Content -LiteralPath $indexPath -Raw | ConvertFrom-Json -AsHashtable
    $prepared = foreach ($name in $packages.Keys) {
        $path = $packages[$name]
        $zip = [IO.Compression.ZipFile]::OpenRead($path)
        try {
            Assert-PublicPackage $zip $name
            $metadata = $zip.GetEntry("$name.json")
            $assembly = $zip.GetEntry("$name.dll")
            $icon = $zip.GetEntry('images/icon.png')
            if (!$metadata -or !$assembly -or !$icon) { throw "Missing plugin manifest, DLL, or icon in $path." }
            $publishedIcon = Join-Path $PSScriptRoot "icons/$name.png"
            $stream = $icon.Open()
            try {
                if ((Get-FileHash -InputStream $stream).Hash -cne (Get-FileHash -LiteralPath $publishedIcon).Hash) {
                    throw "Packaged and repository icons differ for $name."
                }
            }
            finally { $stream.Dispose() }
            $reader = [IO.StreamReader]::new($metadata.Open())
            try { $entry = $reader.ReadToEnd() | ConvertFrom-Json -AsHashtable }
            finally { $reader.Dispose() }
            $prior = $current | Where-Object InternalName -CEQ $name
            if ($entry.InternalName -cne $name -or $entry.AssemblyVersion -notmatch '^\d+\.\d+\.\d+\.\d+$' -or
                !$entry.DalamudApiLevel -or ($prior -and ([version]$entry.AssemblyVersion -lt [version]$prior.AssemblyVersion))) {
                throw "Invalid or older build manifest in $path."
            }
            $assemblyPath = "$($temp.FullName).dll"
            [IO.Compression.ZipFileExtensions]::ExtractToFile($assembly, $assemblyPath, $true)
            if ([Reflection.AssemblyName]::GetAssemblyName($assemblyPath).Version.ToString() -cne $entry.AssemblyVersion) {
                throw "Assembly and manifest versions differ in $path."
            }
            $tag = "$name-$($entry.AssemblyVersion)"
            $entry.RepoUrl = $repoUrl
            $entry.IconUrl = "https://raw.githubusercontent.com/$repo/refs/heads/main/icons/$name.png"
            $entry.DownloadLinkInstall = "$repoUrl/releases/download/$tag/$tag.zip"
            $entry.DownloadLinkUpdate = $entry.DownloadLinkInstall
            $entry.IsHide = $false
            $entry.IsTestingExclusive = $false
            [pscustomobject]@{ Tag = $tag; Path = $path; Entry = $entry }
        }
        finally { $zip.Dispose() }
    }

    foreach ($package in $prepared) {
        $tag = $package.Tag
        $assetName = "$tag.zip"
        $release = $null
        try { $release = Invoke-GitHub GET "$api/releases/tags/$tag" }
        catch {
            if ([int]$_.Exception.Response.StatusCode -ne 404) { throw }
            # GitHub's tag endpoint can omit drafts.
            $release = Invoke-GitHub GET "$api/releases?per_page=100" | Where-Object tag_name -CEQ $tag
        }
        if (!$release) {
            $release = Invoke-GitHub POST "$api/releases" @{
                tag_name = $tag; name = $tag; draft = $true
                body = "Compiled package for Dalamud API $($package.Entry.DalamudApiLevel)."
            }
        }
        $asset = $release.assets | Where-Object name -CEQ $assetName
        $digest = 'sha256:' + (Get-FileHash -LiteralPath $package.Path).Hash.ToLowerInvariant()
        if (!$asset) {
            $upload = $release.upload_url.Split('{')[0]
            if (([uri]$upload).Host -cne 'uploads.github.com') { throw 'Unexpected GitHub upload host.' }
            $asset = Invoke-RestMethod -Method Post -Uri "${upload}?name=$assetName" -Headers $headers `
                -InFile $package.Path -ContentType 'application/zip' -TimeoutSec 60
            if ($asset.digest -cne $digest) { throw "Upload hash mismatch for $assetName." }
        }
        elseif ($asset.digest -cne $digest) {
            # ZIP timestamps can change when Hair Effects is repackaged.
            $downloadHeaders = $headers.Clone()
            $downloadHeaders.Accept = 'application/octet-stream'
            Invoke-WebRequest -Uri "$api/releases/assets/$($asset.id)" -Headers $downloadHeaders -OutFile $remoteZip -TimeoutSec 60
            if (Compare-Object @(Get-ZipInventory $package.Path) @(Get-ZipInventory $remoteZip)) {
                throw "$assetName already exists with different contents. Bump the plugin version."
            }
        }
        if ($asset.state -cne 'uploaded') { throw "GitHub did not finish uploading $assetName." }
        if ($release.draft) {
            $null = Invoke-GitHub PATCH "$api/releases/$($release.id)" @{ draft = $false }
        }
        $visible = Invoke-RestMethod -Uri "$api/releases/tags/$tag" -TimeoutSec 30
        if ($visible.draft -or $asset.id -notin $visible.assets.id) { throw "Public release verification failed for $tag." }
        Write-Output "Verified $assetName on GitHub."
    }

    $json = ConvertTo-Json -InputObject @($prepared.Entry) -Depth 10
    $oldJson = ConvertTo-Json -InputObject @($current) -Depth 10
    if ($json -cne $oldJson) {
        [IO.File]::WriteAllText($indexPath, $json.Replace("`r`n", "`n") + "`n")
        Invoke-ReleaseGit add -- repo.json
        Invoke-ReleaseGit diff --cached --check
        Invoke-ReleaseGit -c user.name=iRobsie -c user.email=71240401+iRobsie@users.noreply.github.com `
            commit -m 'chore: update Dalamud plugin releases'
    }
    Invoke-ReleaseGit push origin main
}
finally {
    Remove-Item -LiteralPath $temp.FullName, $hairZip, $remoteZip, "$($temp.FullName).dll" -ErrorAction SilentlyContinue
}
