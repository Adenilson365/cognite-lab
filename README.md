# Cognite Industrial DevOps Lab

Laboratório local para estudar Industrial DevOps, administração de serviços Windows, automação de deploy e integração de dados industriais em um cenário simulado do setor de petróleo. A etapa inicial entrega três VMs com Vagrant e VirtualBox. Ela funciona sem acesso ao Cognite Data Fusion (CDF).

## Arquitetura

```mermaid
flowchart LR
    internet((Internet))
    host["Host · Vagrant e VirtualBox"]
    nat["NAT por VM"]
    private["Host-only · 192.168.56.0/24"]
    opc["opc-server<br/>Ubuntu 24.04 LTS · .10"]
    win["cognite-extractor<br/>Windows Server 2022 · .20"]
    mon["monitoring<br/>Ubuntu 24.04 LTS · .30"]

    host --- private
    private --- opc & win & mon
    opc & win & mon --> nat
    nat --> internet
    host -. "SSH e WinRM via loopback" .-> nat
```

| VM e hostname DNS | IPv4 Host-only | vCPU | RAM |
| --- | --- | ---: | ---: |
| `opc-server` | `192.168.56.150` | 2 | 2048 MiB |
| `cognite-extractor` | `192.168.56.160` | 2 | 4096 MiB |
| `monitoring` | `192.168.56.151` | 2 | 4096 MiB |

O NAT fornece saída para a internet. A Host-only permite tráfego entre o host e os convidados. A bridge é opcional e fica desabilitada por padrão. Consulte [arquitetura e preparação da box Windows](docs/architecture.md) e [rede e RDP](docs/networking.md).

## Pré-requisitos

- Use um host x86-64 com VT-x ou AMD-V habilitado no firmware. As três VMs somam 6 vCPU e 10 GiB de RAM. Planeje 16 GiB de RAM no host para rodá-las juntas e 60 GiB livres como ponto de partida para ISOs, cache de boxes e discos dinâmicos. Se houver pressão de memória ou disco, inicie uma VM por vez.
- Instale o VirtualBox para seu sistema operacional e o Vagrant 2.4 ou posterior. Use uma combinação suportada pelo provider do Vagrant. No Linux, o VirtualBox precisa do módulo do kernel e do dispositivo `/dev/vboxdrv`. [Downloads do VirtualBox](https://www.virtualbox.org/wiki/Downloads) · [Instalação do Vagrant](https://developer.hashicorp.com/vagrant/install) · [Provider VirtualBox](https://developer.hashicorp.com/vagrant/docs/providers/virtualbox)
- Use um terminal Bash com cliente OpenSSH e `ping`. Em um host Windows, os exemplos podem ser executados no Git Bash com Vagrant e VirtualBox nativos no `PATH`.

```bash
vagrant --version
VBoxManage --version
```

## Boxes

**Ubuntu.** O padrão é `bento/ubuntu-24.04`, do projeto Chef Bento. O Vagrant baixa a imagem no primeiro `up`, ou você pode instalá-la antecipadamente.

```bash
vagrant box add bento/ubuntu-24.04 --provider virtualbox --architecture amd64
```

A HashiCorp anunciou o encerramento das operações do HCP Vagrant Registry em 31 de dezembro de 2026. A instalação a partir de uma cópia verificada da box ou de uma imagem construída a partir da ISO da Canonical está descrita em [arquitetura](docs/architecture.md#box-ubuntu-local). [Chef Bento](https://github.com/chef/bento) · [Cronograma do HCP Vagrant](https://docs.hashicorp.com/hcp/docs/vagrant/hcp-vagrant-eol)

**Windows.** Prepare e registre a box local `local/windows-server-2022` usando a ISO da Microsoft e a [receita de preparação do WinRM](docs/architecture.md#box-windows-server-2022). A edição Evaluation expira em 180 dias e precisa de ativação pela internet nos primeiros 10 dias. Use-a conforme os termos da Microsoft. [Microsoft Evaluation Center](https://www.microsoft.com/en-us/evalcenter/evaluate-windows-server-2022)

## Configuração

Use [.env.example](.env.example) como referência. O Vagrant lê as variáveis exportadas pelo terminal. Para carregar uma cópia pessoal em Bash, use `set -a; source ./.env; set +a` com um arquivo que você controla. Exporte a senha do Windows separadamente, na sessão que executará o Vagrant, sem gravá-la no arquivo.

| Variável | Padrão | Uso |
| --- | --- | --- |
| `LAB_NETWORK` | `192.168.56` | Três octetos de uma rede privada /24. Reserve `10.0.2.0/24` para o NAT. |
| `LAB_ENABLE_BRIDGE` | `false` | Aceita `true` ou `false`. |
| `LAB_BRIDGE_INTERFACE` | vazio | Obrigatória com bridge habilitada. Use o nome exibido por `VBoxManage list bridgedifs`. |
| `LAB_SSH_PUBLIC_KEY` | detecção automática | Caminho de um arquivo público OpenSSH `.pub`. Procura `id_ed25519.pub`, `id_ecdsa.pub` e `id_rsa.pub` em `~/.ssh`, nessa ordem. |
| `LAB_LINUX_BOX` | `bento/ubuntu-24.04` | Nome registrado de uma box Ubuntu 24.04 para VirtualBox. |
| `LAB_WINDOWS_BOX` | `local/windows-server-2022` | Nome registrado de uma box preparada sob os mesmos requisitos. |
| `LAB_WINDOWS_USER` | `Administrator` | Nome do administrador local integrado, conforme o idioma da instalação. |
| `LAB_WINDOWS_PASSWORD` | vazio | Senha exclusiva da box, obrigatória para iniciar e provisionar a VM Windows. |
| `LAB_OPC_CPU` / `LAB_OPC_MEMORY` | `2` / `2048` | vCPU e MiB para `opc-server`. |
| `LAB_EXTRACTOR_CPU` / `LAB_EXTRACTOR_MEMORY` | `2` / `4096` | vCPU e MiB para `cognite-extractor`. |
| `LAB_MONITORING_CPU` / `LAB_MONITORING_MEMORY` | `2` / `4096` | vCPU e MiB para `monitoring`. |
| `LAB_TEST_NAMES` | `false` | Ativa a checagem de nomes entre convidados quando os registros já existem. |

Os valores de vCPU devem estar entre 1 e 32. A RAM deve ser um inteiro positivo em MiB e precisa ser compatível com o host e o convidado. Um valor vazio usa o padrão da variável. Após mudar IP ou recursos de uma VM existente, execute `vagrant reload --provision <vm>`.

```bash
# Após preparar a box Windows, na mesma sessão dos comandos do Vagrant.
read -r -s -p 'Senha do administrador local da box Windows: ' LAB_WINDOWS_PASSWORD
printf '\n'
export LAB_WINDOWS_PASSWORD

# Se necessário, exporte o nome localizado mostrado por Get-LocalUser na VM base.
# export LAB_WINDOWS_USER='nome-local-da-conta'
```

## Provisionar e acessar

```bash
vagrant validate
vagrant status
vagrant up --provider=virtualbox
```

Se o VirtualBox já for o provider padrão, `vagrant up` inicia as três VMs. Para iniciar uma específica, use:

```bash
vagrant up opc-server
vagrant up cognite-extractor
vagrant up monitoring
```

Nos convidados Linux, o Vagrant usa a conta `vagrant` e administra sua própria chave SSH. O bootstrap desabilita autenticação SSH por senha e autoriza a chave pública do host, se encontrada. Para revogar uma chave adicionada, remova a linha pública correspondente de `~vagrant/.ssh/authorized_keys` nos convidados.

```bash
vagrant ssh opc-server
vagrant ssh monitoring
ssh -i ~/.ssh/id_ed25519 vagrant@192.168.56.10  # se esta for a chave autorizada
```

A CLI `vagrant winrm cognite-extractor` recebe comandos com `-c`. Para uma sessão com interface gráfica, use o console do VirtualBox ou configure [RDP restrito à Host-only](docs/networking.md#rdp-opcional).

```bash
vagrant winrm cognite-extractor -c '[System.Net.Dns]::GetHostName()'
vagrant winrm cognite-extractor -c 'Get-TimeZone'
```

## Validação

Com as três VMs em execução, use o mesmo ambiente de variáveis do provisionamento.

```bash
bash tests/test-infrastructure.sh
# Depois de configurar resolução entre os convidados
LAB_TEST_NAMES=true bash tests/test-infrastructure.sh
```

O executor verifica SSH e WinRM autenticados, acessibilidade a partir do host, conectividade nos dois sentidos entre cada par de VMs, IPv4 /24, rotas NAT, hostnames, timezones, vCPU, RAM visível, pacotes Linux e diretórios Windows. O script PowerShell é executado dentro do Windows via WinRM. A RAM visível pode ficar até 10% abaixo da configurada devido à reserva do sistema. Cada verificação imprime `PASS` ou `FAIL`, e o executor retorna `0` em sucesso ou `1` se houver falha. `vagrant validate` verifica a configuração declarativa.

## Operação e troubleshooting

| Comando | Ação |
| --- | --- |
| `vagrant provision` | Reaplica os bootstraps. |
| `vagrant reload` | Reinicia a VM e reaplica a configuração de hardware e rede. Use `--provision` para executar novamente o bootstrap. |
| `vagrant halt` | Desliga as VMs. |
| `vagrant suspend` | Salva o estado em disco. |
| `vagrant resume` | Retoma o estado salvo. |
| `vagrant destroy` | Exclui as VMs do projeto e seus discos após confirmação. |

Os comandos aceitam o nome de uma VM para operar individualmente. Faça backup dos dados importantes antes de destruir as VMs. Para recriar o ambiente, restaure as variáveis e execute `vagrant up --provider=virtualbox` seguido dos testes. As boxes registradas continuam disponíveis para reutilização. Para falhas no provider, conflitos com VPN, SSH, WinRM e provisionamento, consulte [troubleshooting](docs/troubleshooting.md).

## Próximas etapas

1. Montar um simulador OPC UA e gerar dados industriais sintéticos.
2. Configurar e operar o Cognite OPC UA Extractor como serviço Windows. Avaliar destino local, como InfluxDB, conforme suporte da versão.
3. Adicionar InfluxDB, Prometheus, Grafana e Alertmanager.
4. Automatizar deploy e rollback com PowerShell, GitHub Actions e runner self-hosted.
5. Integrar Cognite Toolkit e CDF quando um projeto CDF estiver disponível.
