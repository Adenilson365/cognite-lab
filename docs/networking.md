# Rede

| Adaptador | Modo VirtualBox | Endereçamento e finalidade |
| --- | --- | --- |
| 1 | NAT individual | DHCP do VirtualBox. Acesso de saída à internet. O gateway padrão do NAT é `10.0.2.2`. |
| 2 | Host-only | `192.168.56.0/24` por padrão. Host e VMs compartilham a sub-rede. As VMs usam `.10`, `.20` e `.30`. |
| 3 | Bridge opcional | DHCP da rede física. Clientes da LAN acessam os serviços explicitamente autorizados no convidado. |

O VirtualBox normalmente usa `192.168.56.1` para a interface do host. Não adicione gateway à interface Host-only. O loopback do host é usado nos redirecionamentos SSH do Vagrant e no WinRM do Windows. O WinRM é encaminhado para o adaptador NAT do convidado, com porta inicial `127.0.0.1:55985`. O Vagrant pode ajustar a porta em caso de conflito. A regra Windows para ICMPv4 responde somente pelo IP Host-only e para origens da sua sub-rede. [Redes do VirtualBox](https://docs.oracle.com/en/virtualization/virtualbox/7.1/user/networkingdetails.html) · [Encaminhamento Vagrant](https://developer.hashicorp.com/vagrant/docs/networking/forwarded_ports)

## Alterar a sub-rede

No host, verifique as rotas e redes existentes antes de escolher outro prefixo para `LAB_NETWORK`.

```bash
VBoxManage list hostonlyifs
VBoxManage list dhcpservers
ip -4 route                # host Linux
```

Se uma VPN ou LAN usar `192.168.56.0/24`, escolha uma sub-rede privada livre, por exemplo `192.168.57.0/24`, com `export LAB_NETWORK=192.168.57`. Em hosts Linux, macOS e Solaris, a faixa Host-only permitida por padrão é `192.168.56.0/21`. Para usar outra faixa, o administrador do host precisa autorizar o CIDR específico em `/etc/vbox/networks.conf`. Evite sobreposições com outras VMs, DHCP local, VPN, rotas corporativas e o NAT `10.0.2.0/24`. Aplique o novo prefixo com `vagrant reload --provision` nas VMs em execução. [Limites de rede Host-only](https://docs.oracle.com/en/virtualization/virtualbox/7.1/user/networkingdetails.html)

## Bridge opcional

Faça o primeiro provisionamento com bridge desabilitada, para que a chave SSH de bootstrap do Vagrant seja substituída e a configuração de acesso seja aplicada antes de conectar os convidados à LAN.

```bash
VBoxManage list bridgedifs
export LAB_ENABLE_BRIDGE=true
export LAB_BRIDGE_INTERFACE='nome exibido no campo Name'
vagrant reload --provision
```

Use uma interface ativa e uma LAN de laboratório. O Vagrantfile verifica se a interface informada está disponível antes de iniciar ou recarregar a VM. Confirme o IP recebido no convidado. VLANs, Wi-Fi, políticas de NAC e VPNs podem impedir a atribuição DHCP ou o tráfego entre clientes. Verifique também a rota padrão caso o DHCP da LAN anuncie um gateway.

Os serviços já ativos nas VMs podem responder pela bridge conforme o firewall do convidado. Restrinja as origens autorizadas antes de adicionar serviços. Para remover a bridge, exporte `LAB_ENABLE_BRIDGE=false` e execute `vagrant reload`. [Rede pública no Vagrant](https://developer.hashicorp.com/vagrant/docs/networking/public_network)

## Resolução de nomes

Use os IPs para acesso direto. Se quiser resolver nomes, publique registros no DNS do laboratório ou adicione estes mapeamentos ao arquivo `hosts` de cada convidado e, opcionalmente, do host. No Linux use `/etc/hosts`, e no Windows use `C:\Windows\System32\drivers\etc\hosts`.

```text
192.168.56.10 opc-server
192.168.56.20 cognite-extractor
192.168.56.30 monitoring
```

Ajuste os endereços ao prefixo escolhido. Rode `LAB_TEST_NAMES=true bash tests/test-infrastructure.sh` para verificar a resolução dos nomes dos demais convidados para seus IPs Host-only.

## RDP opcional

O RDP requer habilitação manual no Windows. Pelo console do VirtualBox, habilite Área de Trabalho Remota mantendo a Autenticação em Nível de Rede (NLA). No Firewall do Windows com Segurança Avançada, limite a regra de entrada TCP 3389 ao endereço **local** Host-only do Windows (por padrão `192.168.56.20`) e ao endereço **remoto** Host-only do host (por padrão `192.168.56.1`). Verifique também a regra UDP 3389, se habilitada, e aplique o mesmo escopo. Autorize somente a conta que usará o acesso.

Conecte o cliente RDP do host ao endereço Host-only da VM, por exemplo com `mstsc /v:192.168.56.20` em um host Windows. Mantenha a porta sem redirecionamento NAT e sem acesso pela bridge. [Acesso por Área de Trabalho Remota](https://learn.microsoft.com/en-us/windows-server/remote/remote-desktop-services/remotepc/remote-desktop-allow-access)
