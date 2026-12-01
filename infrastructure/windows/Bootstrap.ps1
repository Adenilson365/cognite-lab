#Requires -Version 5.1
$ErrorActionPreference = 'Stop'

function Write-LabLog {
    param([string]$Message)

    $line = '[{0}] {1}' -f (Get-Date -Format o), $Message
    Write-Output $line
    if ($script:logPath) {
        Add-Content -LiteralPath $script:logPath -Value $line -Encoding UTF8
    }
}

$script:logPath = $null
try {
    $computer = Get-CimInstance -ClassName Win32_ComputerSystem
    $os = Get-CimInstance -ClassName Win32_OperatingSystem
    if ($os.BuildNumber -ne '20348' -or $os.ProductType -ne 3 -or $computer.PartOfDomain) {
        throw 'Use uma box Windows Server 2022 em grupo de trabalho.'
    }
    if ($PSVersionTable.PSEdition -ne 'Desktop' -or
        $PSVersionTable.PSVersion -lt [version]'5.1') {
        throw 'O provisionamento requer Windows PowerShell 5.1.'
    }

    # O Vagrant aplica o nome DNS do Windows e aguarda a reinicializacao.
    if ($computer.DNSHostName -ne $env:LAB_GUEST_HOSTNAME) {
        throw "Nome DNS inesperado: $($computer.DNSHostName). Esperado: $env:LAB_GUEST_HOSTNAME."
    }
    if ((Get-TimeZone).Id -ne 'E. South America Standard Time') {
        Set-TimeZone -Id 'E. South America Standard Time'
    }

    $directories = @(
        'C:\Cognite', 'C:\Cognite\Extractors', 'C:\Cognite\Config',
        'C:\Cognite\Logs', 'C:\Cognite\Certificates', 'C:\Cognite\Backups',
        'C:\Cognite\Scripts', 'C:\Cognite\Artifacts', 'C:\ActionsRunner'
    )
    foreach ($directory in $directories) {
        if (-not (Test-Path -LiteralPath $directory -PathType Container)) {
            New-Item -Path $directory -ItemType Directory | Out-Null
        }
    }
    $script:logPath = 'C:\Cognite\Logs\bootstrap.log'

    $labInterface = Get-NetIPAddress -AddressFamily IPv4 -IPAddress $env:LAB_GUEST_IP
    if ($labInterface.PrefixLength -ne 24 -or $labInterface.AddressState -ne 'Preferred') {
        throw "IPv4 Host-only invalido: $env:LAB_GUEST_IP. Esperado: /24 com estado Preferred."
    }
    $natInterface = Get-NetIPAddress -AddressFamily IPv4 -IPAddress '10.0.2.15'
    if (-not (Get-NetRoute -AddressFamily IPv4 -InterfaceIndex $natInterface.InterfaceIndex |
        Where-Object { $_.DestinationPrefix -eq '0.0.0.0/0' -and $_.NextHop -eq '10.0.2.2' })) {
        throw 'A interface NAT padrao do VirtualBox precisa ter uma rota via 10.0.2.2.'
    }
    if (-not (Test-Connection -ComputerName '10.0.2.2' -Count 1 -Quiet -ErrorAction SilentlyContinue)) {
        Write-LabLog 'AVISO: gateway NAT sem resposta ICMP. Verifique a saida pelo NAT.'
    }

    # Set-Service -Name WinRM -StartupType Automatic
    # Start-Service -Name WinRM
    # $winrmRule = Get-NetFirewallRule -Name 'CogniteLab-WinRM-NAT' -Enabled True -Direction Inbound -Action Allow
    # $winrmAddresses = $winrmRule | Get-NetFirewallAddressFilter
    # $winrmInterface = $winrmRule | Get-NetFirewallInterfaceFilter
    # $winrmPort = $winrmRule | Get-NetFirewallPortFilter
    # if (($winrmAddresses.LocalAddress -join ',') -ne '10.0.2.15' -or
    #     ($winrmInterface.InterfaceAlias -join ',') -ne $natInterface.InterfaceAlias -or
    #     $winrmPort.Protocol -ne 'TCP' -or ($winrmPort.LocalPort -join ',') -ne '5985') {
    #     throw 'A regra do WinRM precisa estar restrita ao adaptador NAT da box.'
    # }
    # if (Get-NetFirewallRule -Name 'WINRM-HTTP-In-TCP*' -Enabled True -ErrorAction SilentlyContinue) {
    #     throw 'A box ainda possui regras WinRM padrao habilitadas. Revise a preparacao na documentacao.'
    # }
    # $basic = Get-Item -LiteralPath 'WSMan:\localhost\Service\Auth\Basic'
    # $unencrypted = Get-Item -LiteralPath 'WSMan:\localhost\Service\AllowUnencrypted'
    # if ($basic.Value -ne 'false' -or $unencrypted.Value -ne 'false') {
    #     throw 'Desabilite autenticacao Basic e mensagens WinRM sem criptografia na box.'
    # }
    Set-Service -Name WinRM -StartupType Automatic
    Start-Service -Name WinRM

    $winrmRule = Get-NetFirewallRule -Name 'CogniteLab-WinRM-NAT' |
        Where-Object {
            $_.Enabled -eq 'True' -and
            $_.Direction -eq 'Inbound' -and
            $_.Action -eq 'Allow'
        }

    if (-not $winrmRule) {
        throw 'Regra CogniteLab-WinRM-NAT inexistente ou invalida.'
    }

    $winrmAddresses = $winrmRule | Get-NetFirewallAddressFilter
    $winrmInterface = $winrmRule | Get-NetFirewallInterfaceFilter
    $winrmPort = $winrmRule | Get-NetFirewallPortFilter

    if (($winrmAddresses.LocalAddress -join ',') -ne '10.0.2.15' -or
        ($winrmInterface.InterfaceAlias -join ',') -ne $natInterface.InterfaceAlias -or
        $winrmPort.Protocol -ne 'TCP' -or
        ($winrmPort.LocalPort -join ',') -ne '5985') {
        throw 'A regra do WinRM precisa estar restrita ao adaptador NAT da box.'
    }

    $defaultWinrmRules = Get-NetFirewallRule `
        -Name 'WINRM-HTTP-In-TCP*' `
        -ErrorAction SilentlyContinue |
        Where-Object { $_.Enabled -eq 'True' }

    if ($defaultWinrmRules) {
        throw 'A box ainda possui regras WinRM padrao habilitadas.'
    }

    $basic = Get-Item -LiteralPath 'WSMan:\localhost\Service\Auth\Basic'
    $unencrypted = Get-Item -LiteralPath 'WSMan:\localhost\Service\AllowUnencrypted'

    if ($basic.Value -ne 'false' -or $unencrypted.Value -ne 'false') {
        throw 'Desabilite autenticacao Basic e mensagens WinRM sem criptografia na box.'
    }

    $icmpRule = @{
        Name = 'CogniteLab-ICMPv4'
        Direction = 'Inbound'
        Action = 'Allow'
        Enabled = 'True'
        Profile = 'Any'
        Protocol = 'ICMPv4'
        IcmpType = '8'
        InterfaceAlias = $labInterface.InterfaceAlias
        LocalAddress = $env:LAB_GUEST_IP
        RemoteAddress = $env:LAB_PRIVATE_SUBNET
    }
    if (Get-NetFirewallRule -Name $icmpRule.Name -ErrorAction SilentlyContinue) {
        Set-NetFirewallRule @icmpRule | Out-Null
    } else {
        New-NetFirewallRule @icmpRule -DisplayName 'Cognite Lab ICMPv4 Host-only' | Out-Null
    }

    Write-LabLog "Host $($computer.DNSHostName), IPv4 $env:LAB_GUEST_IP/24, WinRM ativo via NAT."
    Write-LabLog "Windows: $($os.Caption). PowerShell: $($PSVersionTable.PSVersion)."
    Write-LabLog ("Recursos: {0} vCPU, {1:N0} MiB RAM visivel, {2:N1} GiB livres em C:." -f
        $computer.NumberOfLogicalProcessors, ($os.TotalVisibleMemorySize / 1024), ((Get-PSDrive -Name C).Free / 1GB))
} catch {
    $message = $_.Exception.Message
    Write-LabLog "FAIL $message"
    throw
}
