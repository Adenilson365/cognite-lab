# Troubleshooting

## VirtualBox indisponível

Confira `vagrant --version` e `VBoxManage --version`. No Linux, se o VirtualBox indicar ausência de `/dev/vboxdrv`, verifique se os módulos foram compilados para o kernel em uso e se o Secure Boot os aceita. Siga a instalação do pacote da distribuição ou da Oracle para corrigir os módulos. Se `vagrant validate` reclamar do provider nesse estado, `vagrant validate --ignore-provider` permite verificar a configuração do Vagrant separadamente. [Instalação do VirtualBox no Linux](https://docs.oracle.com/en/virtualization/virtualbox/7.1/user/installation.html)

## Box indisponível ou incompatível

Confira `vagrant box list` e o alias exportado. O Windows exige uma box local VirtualBox de Server 2022 x86-64 preparada conforme [a receita](architecture.md#box-windows-server-2022). Para Ubuntu, confira a arquitetura no registro ou use [uma box local verificada](architecture.md#box-ubuntu-local). Preserve espaço para a cópia importada da caixa, discos dinâmicos e estados salvos.

## Rede privada ou resolução falha

Compare o prefixo com rotas da VPN e outras redes Host-only em `VBoxManage list hostonlyifs`. No Ubuntu, confira `ip -br address` e `ip route`. No Windows, confira `Get-NetIPAddress -AddressFamily IPv4`, `Get-NetRoute -AddressFamily IPv4` e a regra `Get-NetFirewallRule -Name CogniteLab-ICMPv4`. Se o IP funcionar e o nome falhar, revise os registros DNS ou os arquivos `hosts` usados por cada convidado.

## SSH indisponível

Use `vagrant ssh-config opc-server` para verificar o IP, porta e identidade usados pelo Vagrant. Pelo console do convidado, confira `systemctl status ssh.service` e `journalctl -u ssh.service -b`. Para o acesso direto com a chave do host, verifique o caminho `.pub` usado no provisionamento e as permissões do `authorized_keys` da conta `vagrant`.

## WinRM indisponível

Confirme a senha e o nome local da conta na sessão atual. Pelo console do Windows, verifique `Get-Service WinRM`, `winrm enumerate winrm/config/listener`, o IPv4 do NAT e os filtros da regra `CogniteLab-WinRM-NAT`. A regra e o listener precisam existir na base, antes do primeiro contato do Vagrant. No host Windows, `Test-NetConnection 127.0.0.1 -Port 55985` verifica a porta TCP inicial. O Vagrant pode selecionar outra porta se ela estiver ocupada. A configuração mostrada por `vagrant winrm-config cognite-extractor` pode incluir a senha, portanto mantenha sua saída local. [CLI winrm-config](https://developer.hashicorp.com/vagrant/docs/cli/winrm_config)

## Bootstrap falha

No Ubuntu, confira os repositórios APT e a resolução externa antes de repetir `vagrant provision <vm>`. No Windows, revise a saída do Vagrant e `C:\Cognite\Logs\bootstrap.log`. Depois da correção, execute novamente o provisionamento da VM e rode `bash tests/test-infrastructure.sh` com as três VMs ativas.
