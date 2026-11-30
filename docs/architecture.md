# Arquitetura e imagens base

O [Vagrantfile](../Vagrantfile) descreve as três máquinas e aplica recursos, redes e hostname pelo provider VirtualBox. O provisionamento usa [Bash](../infrastructure/linux/bootstrap.sh) nos convidados Ubuntu e [Windows PowerShell 5.1](../infrastructure/windows/Bootstrap.ps1) no convidado Windows. As pastas compartilhadas do projeto ficam desabilitadas. Vagrant transmite os scripts pelo comunicador de cada convidado.

| VM | Papel previsto |
| --- | --- |
| `opc-server` | Simulador e servidor OPC UA. |
| `cognite-extractor` | Serviços Windows e extração de dados industriais. |
| `monitoring` | Armazenamento local de séries temporais, métricas e alertas. |

O bootstrap Linux habilita o SSH, ajusta o fuso e instala ferramentas básicas via APT. O bootstrap Windows valida a base, configura o fuso, cria os diretórios sob `C:\Cognite` e `C:\ActionsRunner`, aplica a regra de ICMPv4 da Host-only e registra o inventário em `C:\Cognite\Logs\bootstrap.log`. O Vagrant altera o nome do Windows e aguarda a reinicialização. A validação consulta o hostname DNS `cognite-extractor`. O nome NetBIOS pode ser truncado a 15 caracteres. [Nomes de computador no Windows](https://learn.microsoft.com/en-us/windows/win32/sysinfo/computer-names)

## Box Ubuntu local

Para guardar uma versão disponível no registro, escolha a release no [catálogo Bento](https://portal.cloud.hashicorp.com/vagrant/discover/bento/ubuntu-24.04), confira o provedor e guarde uma cópia verificada do arquivo `.box` junto com a versão e o checksum do publicador. A instalação local usa um alias.

```bash
vagrant box add --name local/ubuntu-24.04 --provider virtualbox ./artifacts/ubuntu-24.04.box
export LAB_LINUX_BOX=local/ubuntu-24.04
```

Também é possível criar a imagem local usando a ISO oficial do Ubuntu Server 24.04 LTS. Instale-a em uma VM VirtualBox x86-64, com o primeiro adaptador em NAT por DHCP. Selecione OpenSSH na instalação, use a conta `vagrant` e conceda a ela `sudo` sem senha para que o bootstrap possa rodar como root. Instale as Guest Additions conforme o guia do VirtualBox. Para o primeiro acesso do Vagrant, instale a chave **pública** de bootstrap oficial do Vagrant em `/home/vagrant/.ssh/authorized_keys` com dono `vagrant`, diretório `0700` e arquivo `0600`. O Vagrant substitui a chave de bootstrap em cada VM importada pelo laboratório. Mantenha essa base isolada em NAT.

Com a VM base desligada e a ISO e mídias auxiliares desmontadas, empacote-a com `vagrant package --base ubuntu-2404-base --output ./artifacts/ubuntu-24.04.box`, substituindo `ubuntu-2404-base` pelo nome usado no VirtualBox. Registre a box com o comando acima. A pasta `artifacts/` precisa existir antes do empacotamento. [ISO Ubuntu Server](https://releases.ubuntu.com/24.04/) · [Requisitos de uma box base](https://developer.hashicorp.com/vagrant/docs/boxes/base) · [Box VirtualBox](https://developer.hashicorp.com/vagrant/docs/providers/virtualbox/boxes) · [Chave pública de bootstrap do Vagrant](https://github.com/hashicorp/vagrant/blob/main/keys/vagrant.pub)

## Box Windows Server 2022

1. Baixe a ISO x64 do Microsoft Evaluation Center ou utilize uma mídia devidamente licenciada. Crie uma VM base no VirtualBox, por exemplo `windows-server-2022-base`, com adaptador **1 em NAT**, DHCP padrão (`10.0.2.15`) e sem adaptadores adicionais. Use grupo de trabalho. Escolha Desktop Experience se quiser interface gráfica no console ou via RDP. [Microsoft Evaluation Center](https://www.microsoft.com/en-us/evalcenter/evaluate-windows-server-2022)
2. Defina uma senha forte e exclusiva para a conta administrativa local integrada (SID terminado em `-500`). A conta deve estar habilitada. Obtenha o nome localizado com `Get-LocalUser | Where-Object { $_.SID.Value -match '-500$' } | Select-Object Name`. Instale as atualizações e as Guest Additions, ative a avaliação conforme os termos e mantenha o Windows Defender e o firewall ativos.
3. No **console** da VM base, em Windows PowerShell elevado, prepare o WinRM antes de empacotar. O Vagrant precisa do WinRM para configurar os adaptadores e enviar o bootstrap. Esta configuração usa Negotiate sobre HTTP com criptografia das mensagens, encaminhamento NAT em loopback e uma regra de firewall vinculada à interface NAT. [Configuração do WinRM](https://learn.microsoft.com/en-us/windows/win32/winrm/installation-and-configuration-for-windows-remote-management) · [WinRM no Vagrant](https://developer.hashicorp.com/vagrant/docs/vagrantfile/winrm_settings)

   ```powershell
   $ErrorActionPreference = 'Stop'
   $nat = Get-NetIPAddress -AddressFamily IPv4 -IPAddress '10.0.2.15'
   Enable-PSRemoting -Force -SkipNetworkProfileCheck
   Set-Service -Name WinRM -StartupType Automatic
   Set-Item -Path WSMan:\localhost\Service\Auth\Negotiate -Value $true
   Set-Item -Path WSMan:\localhost\Service\Auth\Basic -Value $false
   Set-Item -Path WSMan:\localhost\Service\AllowUnencrypted -Value $false

   $rule = @{
       Name = 'CogniteLab-WinRM-NAT'
       Direction = 'Inbound'
       Action = 'Allow'
       Enabled = 'True'
       Profile = 'Any'
       Protocol = 'TCP'
       LocalPort = 5985
       LocalAddress = '10.0.2.15'
       InterfaceAlias = $nat.InterfaceAlias
   }
   if (Get-NetFirewallRule -Name $rule.Name -ErrorAction SilentlyContinue) {
       Set-NetFirewallRule @rule
   } else {
       New-NetFirewallRule @rule -DisplayName 'Cognite Lab WinRM NAT'
   }
   Get-NetFirewallRule -Name 'WINRM-HTTP-In-TCP*' | Disable-NetFirewallRule
   winrm enumerate winrm/config/listener
   ```

   Confirme que há um listener HTTP na porta 5985. Em uma imagem reaproveitada, verifique também regras adicionais para TCP 5985/5986 e mantenha o acesso administrativo limitado à configuração do laboratório. Preserve a atribuição da interface NAT ao empacotar a VM.
4. Remova a ISO e mídias auxiliares, desligue a VM base e empacote pelo nome mostrado no VirtualBox. Guarde a box localmente com acesso restrito, pois o disco inclui a instalação do Windows e a conta administrativa configurada. [Empacotamento de uma VM VirtualBox](https://developer.hashicorp.com/vagrant/docs/cli/package)

   ```bash
   mkdir -p artifacts
   vagrant package --base windows-server-2022-base --output ./artifacts/windows-server-2022.box
   vagrant box add --name local/windows-server-2022 --provider virtualbox ./artifacts/windows-server-2022.box
   vagrant box list
   ```

5. Exporte `LAB_WINDOWS_USER` se a conta integrada usar um nome localizado e forneça `LAB_WINDOWS_PASSWORD` em cada sessão do terminal. Se registrar outro alias, exporte também `LAB_WINDOWS_BOX`. Para o primeiro boot, use `vagrant up cognite-extractor --provider=virtualbox` e confira `vagrant winrm cognite-extractor -c 'Get-Service WinRM'`.
