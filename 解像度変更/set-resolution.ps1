param(
    [int]$Width,
    [int]$Height,
    [string]$ChannelId = "101",
    [string]$Camera = "",
    [string]$EnvPath = (Join-Path $PSScriptRoot "..\.env")
)

Set-StrictMode -Version Latest
$ErrorActionPreference = "Stop"

function Read-DotEnv {
    param([string]$Path)

    if (-not (Test-Path -LiteralPath $Path)) {
        throw ".env file was not found: $Path"
    }

    $values = @{}
    foreach ($line in Get-Content -LiteralPath $Path) {
        $trimmed = $line.Trim()
        if ($trimmed.Length -eq 0 -or $trimmed.StartsWith("#")) {
            continue
        }

        $parts = $trimmed -split "=", 2
        if ($parts.Count -ne 2) {
            continue
        }

        $key = $parts[0].Trim()
        $value = $parts[1].Trim()
        if (($value.StartsWith('"') -and $value.EndsWith('"')) -or ($value.StartsWith("'") -and $value.EndsWith("'"))) {
            $value = $value.Substring(1, $value.Length - 2)
        }

        $values[$key] = $value
    }

    return $values
}

function Get-RequiredValue {
    param(
        [hashtable]$Values,
        [string]$Key,
        [string]$Camera = ""
    )

    $prefix = Get-CameraPrefix -Camera $Camera
    $cameraKey = "${prefix}_${Key}"
    $fallbackKey = "CAMERA_${Key}"

    if ($Values.ContainsKey($cameraKey) -and -not [string]::IsNullOrWhiteSpace($Values[$cameraKey])) {
        return $Values[$cameraKey]
    }

    if ([string]::IsNullOrWhiteSpace($Camera) -and $Values.ContainsKey($fallbackKey) -and -not [string]::IsNullOrWhiteSpace($Values[$fallbackKey])) {
        return $Values[$fallbackKey]
    }

    throw "Required environment value is missing: $cameraKey"
}

function Get-OptionalValue {
    param(
        [hashtable]$Values,
        [string]$Key,
        [string]$Camera = "",
        [string]$DefaultValue
    )

    $prefix = Get-CameraPrefix -Camera $Camera
    $cameraKey = "${prefix}_${Key}"
    $fallbackKey = "CAMERA_${Key}"

    if ($Values.ContainsKey($cameraKey) -and -not [string]::IsNullOrWhiteSpace($Values[$cameraKey])) {
        return $Values[$cameraKey]
    }

    if ([string]::IsNullOrWhiteSpace($Camera) -and $Values.ContainsKey($fallbackKey) -and -not [string]::IsNullOrWhiteSpace($Values[$fallbackKey])) {
        return $Values[$fallbackKey]
    }

    return $DefaultValue
}

function Get-CameraPrefix {
    param([string]$Camera)

    if ([string]::IsNullOrWhiteSpace($Camera)) {
        return "CAMERA"
    }

    $normalized = ($Camera.ToUpperInvariant() -replace "[^A-Z0-9]+", "_")
    return "CAMERA_${normalized}"
}

function Join-Url {
    param(
        [string]$BaseUrl,
        [string]$Path
    )

    return $BaseUrl.TrimEnd("/") + "/" + $Path.TrimStart("/")
}

function Invoke-IsapiCurl {
    param(
        [string]$Method,
        [string]$Url,
        [string]$Username,
        [string]$Password,
        [string]$BodyFile
    )

    $userPassword = "${Username}:$Password"
    $curlArgs = @(
        "--silent",
        "--show-error",
        "--fail-with-body",
        "--digest",
        "--user",
        $userPassword,
        "--request",
        $Method
    )

    if ($BodyFile) {
        $curlArgs += @(
            "--header",
            "Content-Type: application/xml",
            "--data-binary",
            "@$BodyFile"
        )
    }

    $curlArgs += $Url

    $response = & curl.exe @curlArgs
    if ($LASTEXITCODE -ne 0) {
        throw "curl.exe failed. Method=$Method Url=$Url ExitCode=$LASTEXITCODE"
    }

    return ($response -join "`n")
}

function Find-XmlElement {
    param(
        [xml]$Xml,
        [string[]]$LocalNames
    )

    foreach ($localName in $LocalNames) {
        $node = $Xml.SelectSingleNode("//*[local-name()='$localName']")
        if ($node) {
            return $node
        }
    }

    return $null
}

$envValues = Read-DotEnv -Path $EnvPath

$protocol = Get-RequiredValue -Values $envValues -Key "PROTOCOL" -Camera $Camera
$hostName = Get-RequiredValue -Values $envValues -Key "HOST" -Camera $Camera
$port = Get-RequiredValue -Values $envValues -Key "PORT" -Camera $Camera
$username = Get-RequiredValue -Values $envValues -Key "USERNAME" -Camera $Camera
$password = Get-RequiredValue -Values $envValues -Key "PASSWORD" -Camera $Camera
$basePath = Get-OptionalValue -Values $envValues -Key "BASE_PATH" -Camera $Camera -DefaultValue "/ISAPI"

$baseUrl = "${protocol}://${hostName}:${port}/$($basePath.Trim('/'))"
$channelUrl = Join-Url -BaseUrl $baseUrl -Path "Streaming/channels/$ChannelId"

Write-Host "Camera: $(if ($Camera) { $Camera } else { 'default' })"
Write-Host "GET $channelUrl"
$currentXmlText = Invoke-IsapiCurl -Method "GET" -Url $channelUrl -Username $username -Password $password

[xml]$channelXml = $currentXmlText
$widthNode = Find-XmlElement -Xml $channelXml -LocalNames @("videoResolutionWidth", "resolutionWidth")
$heightNode = Find-XmlElement -Xml $channelXml -LocalNames @("videoResolutionHeight", "resolutionHeight")

if (-not $widthNode -or -not $heightNode) {
    throw "Resolution nodes were not found in the channel XML. Check whether channel $ChannelId supports resolution settings."
}

$currentWidth = [int]$widthNode.InnerText
$currentHeight = [int]$heightNode.InnerText

if (-not $PSBoundParameters.ContainsKey("Width")) {
    $Width = $currentWidth
}

if (-not $PSBoundParameters.ContainsKey("Height")) {
    $Height = $currentHeight
}

$widthNode.InnerText = [string]$Width
$heightNode.InnerText = [string]$Height

$tempFile = [System.IO.Path]::GetTempFileName()
try {
    $utf8NoBom = New-Object System.Text.UTF8Encoding($false)
    [System.IO.File]::WriteAllText($tempFile, $channelXml.OuterXml, $utf8NoBom)

    Write-Host "Current resolution: ${currentWidth}x${currentHeight}"
    Write-Host "PUT resolution: ${Width}x${Height}"
    Invoke-IsapiCurl -Method "PUT" -Url $channelUrl -Username $username -Password $password -BodyFile $tempFile | Out-Null

    $updatedXmlText = Invoke-IsapiCurl -Method "GET" -Url $channelUrl -Username $username -Password $password
    [xml]$updatedXml = $updatedXmlText
    $updatedWidthNode = Find-XmlElement -Xml $updatedXml -LocalNames @("videoResolutionWidth", "resolutionWidth")
    $updatedHeightNode = Find-XmlElement -Xml $updatedXml -LocalNames @("videoResolutionHeight", "resolutionHeight")

    Write-Host "Updated resolution: $($updatedWidthNode.InnerText)x$($updatedHeightNode.InnerText)"

    if ([int]$updatedWidthNode.InnerText -ne $Width -or [int]$updatedHeightNode.InnerText -ne $Height) {
        throw "Resolution update was accepted but the value did not match after verification."
    }

    Write-Host "Resolution update verified."
}
finally {
    if (Test-Path -LiteralPath $tempFile) {
        Remove-Item -LiteralPath $tempFile -Force
    }
}
