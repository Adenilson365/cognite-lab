#Requires -Version 5.1
param(
    [ValidatePattern('^(?:[0-9]{1,3}\.){2}[0-9]{1,3}$')]
    [string]$Network = '192.168.56',
    [ValidateRange(1, 32)]
    [int]$ExpectedCpu = 2,
    [ValidateRange(1, 2147483647)]
    [int]$ExpectedMemoryMiB = 4096,
    [switch]$CheckNames
)

$ErrorActionPreference = 'Stop'
$script:failures = 0
$expectedIP = "$Network.20"
$expectedName = 'cognite-extractor'

function Test-LabCondition {
    param([string]$Label, [scriptblock]$Condition)

    try {
        if (& $Condition) {
            Write-Output "PASS $expectedName $Label"
            return
        }
        Write-Output "FAIL $expectedName $Label"
    } catch {
        Write-Output "FAIL $expectedName ${Label}: $($_.Exception.Message)"
    }
    $script:failures++
}

Test-LabCondition 'Windows PowerShell 5.1' {
    $PSVersionTable.PSEdition -eq 'Desktop' -and
        $PSVersionTable.PSVersion.Major -eq 5 -and $PSVersionTable.PSVersion.Minor -eq 1
}
Test-LabCondition 'Windows Server 2022' {
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    $os.BuildNumber -eq '20348' -and $os.ProductType -eq 3
}
Test-LabCondition 'hostname (DNS)' {
    [System.Net.Dns]::GetHostName() -eq $expectedName
}
Test-LabCondition 'timezone' {
    (Get-TimeZone).Id -eq 'E. South America Standard Time'
}
Test-LabCondition "IPv4 $expectedIP/24" {
    $ip = Get-NetIPAddress -AddressFamily IPv4 -IPAddress $expectedIP
    $ip.PrefixLength -eq 24 -and $ip.AddressState -eq 'Preferred' -and $ip.PrefixOrigin -eq 'Manual'
}
Test-LabCondition 'rota NAT' {
    $nat = Get-NetIPAddress -AddressFamily IPv4 -IPAddress '10.0.2.15'
    [bool](Get-NetRoute -AddressFamily IPv4 -InterfaceIndex $nat.InterfaceIndex |
        Where-Object { $_.DestinationPrefix -eq '0.0.0.0/0' -and $_.NextHop -eq '10.0.2.2' })
}
Test-LabCondition 'WinRM ativo' {
    (Get-Service -Name WinRM).Status -eq 'Running'
}
Test-LabCondition "vCPU ($ExpectedCpu)" {
    (Get-CimInstance -ClassName Win32_ComputerSystem).NumberOfLogicalProcessors -eq $ExpectedCpu
}
Test-LabCondition "RAM (configurada em $ExpectedMemoryMiB MiB)" {
    $visible = (Get-CimInstance -ClassName Win32_OperatingSystem).TotalVisibleMemorySize / 1024
    $visible -ge ($ExpectedMemoryMiB * 0.9) -and $visible -le $ExpectedMemoryMiB
}

$directories = @(
    'C:\Cognite', 'C:\Cognite\Extractors', 'C:\Cognite\Config',
    'C:\Cognite\Logs', 'C:\Cognite\Certificates', 'C:\Cognite\Backups',
    'C:\Cognite\Scripts', 'C:\Cognite\Artifacts', 'C:\ActionsRunner'
)
foreach ($directory in $directories) {
    Test-LabCondition "diretorio $directory" { Test-Path -LiteralPath $directory -PathType Container }
}

$peers = [ordered]@{ 'opc-server' = "$Network.10"; monitoring = "$Network.30" }
$ping = New-Object System.Net.NetworkInformation.Ping
try {
    foreach ($peer in $peers.GetEnumerator()) {
        Test-LabCondition "-> $($peer.Key) ($($peer.Value))" {
            $ping.Send($peer.Value, 2000).Status -eq 'Success'
        }
        if ($CheckNames) {
            Test-LabCondition "resolve $($peer.Key) -> $($peer.Value)" {
                [System.Net.Dns]::GetHostAddresses($peer.Key).IPAddressToString -contains $peer.Value
            }
        }
    }
} finally {
    $ping.Dispose()
}

if ($script:failures -gt 0) { exit 1 }
exit 0
